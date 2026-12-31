separate (Viewer_Desktop.Show)
task body Writer is
   Store : Viewer_Files.Owner;
   Request : Transfer;
   Writable : Boolean := False;

begin
   loop
      select
         accept Start_Work (Item : Transfer) do
            Request := Item;
         end Start_Work;
      or
         terminate;
      end select;
      begin
         case Request.Kind is
            when Startup => Start_Store (Store, Request, Writable);
            when Preferences =>
               Request.Result := (if Viewer_Settings.Save (Store, Request.Config) then Local.Ready else Local.Failed);
            when Restore => Request.Result := Local.Load (Store, Request.Data);
            when Commit => Request.Result := Local.Save (Store, Request.Data);
            when Erase => Request.Result := Local.Delete (Store, Request.Data);
            when Write_JSON | Write_MD | Write_PDF | Write_PNG | Write_All_PNG | Write_Text
               | Write_Copy | Write_Attachment | Write_Pages
               | Write_Redacted | Write_Smaller | Write_Flattened | Write_Linearized | Write_Signed | Write_Protected
            | Write_Unprotected
               | Write_In_Place
               | Write_Pages_In_Place | Write_Stamped | Write_Comments =>
               Request.Result := Export_File (Store, Request);
            when Read_Comments =>
               Request.Result := Viewer_Exchange.Load
                 (Request.Data, To_String (Request.Source), To_String (Request.Target), Request.Imported,
                  Request.Skipped);
            when Add_Trust =>
               Request.Result := Viewer_Trust.Add (Store, To_String (Request.Source), Request.Anchors);
            when Remove_Trust =>
               Request.Result := Viewer_Trust.Remove (Store, Request.Anchors.First_Element, Request.Anchors);
            when Clear_Trust =>
               Request.Result := Viewer_Trust.Forget (Store);
               Request.Anchors := Viewer_Trust.Load (Store);
            when List_Printers | Print_Job | Compare_Job | Media_Job => Print_Work (Request);
         end case;
      exception
         when others =>  --  AQ: audited exception boundary. Return failure through Finish and keep serving requests.
            Request.Result := Local.Failed;
      end;
      select
         accept Finish (Item : out Transfer) do
            Item := Request;
         end Finish;
      or
         terminate;
      end select;
      Request := (others => <>);
   end loop;
end Writer;
