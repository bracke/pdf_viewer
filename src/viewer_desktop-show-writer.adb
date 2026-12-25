separate (Viewer_Desktop.Show)
task body Writer is
   Store : Viewer_Files.Owner;
   Request : Transfer;
   Config : Viewer_Settings.Config;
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
            when Startup =>
               Writable := Viewer_Files.Acquire
                 (Store, (if State_Directory /= "" then State_Directory else Viewer_Files.Directory));
               if not Viewer_Settings.Load (Store, Config) then
                  Request.Result := Local.Damaged;
               else
                  Request.Result := (if Writable then Local.Ready else Local.Read_Only);
               end if;
               Request.Config := Config;
               Request.Locked := Writable;
            when Preferences =>
               Request.Result := (if Viewer_Settings.Save (Store, Request.Config) then Local.Ready else Local.Failed);
            when Restore => Request.Result := Local.Load (Store, Request.Data);
            when Commit => Request.Result := Local.Save (Store, Request.Data);
            when Erase => Request.Result := Local.Delete (Store, Request.Data);
            when Write_JSON | Write_MD =>
               Request.Result := Local.Export (Store, Request.Data, To_String (Request.Source),
                 To_String (Request.Target), Request.Kind = Write_MD, Request.Replace, Request.Permitted);
            when Write_PDF =>
               Request.Result := Viewer_Copies.Save (Store, Request.Data, To_String (Request.Source),
                 To_String (Request.Target), Request.Replace, Request.Permitted);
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
