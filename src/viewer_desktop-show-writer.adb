with Viewer_Stamp_Text;
with Viewer_Accessibility;
with Viewer_Archival;
with Viewer_Batch;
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
               | Write_Redacted | Write_Smaller | Write_Flattened | Write_Linearized | Write_Summary | Write_Signed
               | Write_Protected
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
            when List_Printers | Print_Job | Compare_Job | Media_Job | Archival_Job | Accessibility_Job | Figures_Job
               | Folder_Search_Job =>
               Print_Work (Request);
            when Pictures_Job =>
               Request.Pictured := Viewer_Picture_PDFs.Make
                 (Store, To_String (Request.Other), To_String (Request.Target), Request.Replace, Request.Paper,
                  Request.Picture_Count, Request.Failed_Name);
            when Batch_Job =>
               Request.Batched := Viewer_Batch.Run
                 (Store, To_String (Request.Other), To_String (Request.Target),
                  Hostkit.Resources.Beside_Executable ("share/fonts/urw-base35"), Request.Batch_Kind, Request.Part,
                  Request.Batch_Done, Stamp => Request.Stamp, Shrink => Request.Shrink, Quality => Request.Quality,
                  Fonts_For_Stamp => Viewer_Stamp_Text.Stamp_Fonts
                    (Hostkit.Resources.Beside_Executable ("share/fonts/DejaVuSans.ttf")));
               Request.Result := Local.Ready;
            when Write_Archival =>
               Request.Result := Viewer_Archival.Save
                 (Store, Request.Data, To_String (Request.Source), To_String (Request.Target),
                  Hostkit.Resources.Beside_Executable ("share/fonts/urw-base35"), Request.Fills, Request.Replace,
                  Request.Archive, Request.Part);
            when Write_Accessible =>
               if Request.Fix_Intent = Attach_File and then not Request.Fixes.Attachments.Is_Empty then
                  --  The file is read here, off the interface's task; one that cannot be read is Missing.
                  declare
                     File : Pdflib.Annotation_Copies.Attachment := Request.Fixes.Attachments.First_Element;
                  begin
                     File.Data := Viewer_Files.Read (To_String (Request.Attach_Path),
                                                     Pdflib.Annotation_Copies.Max_Attachment_Bytes);
                     Request.Fixes.Attachments.Replace_Element (1, File);
                     Request.Result := Local.Ready;
                  exception
                     when Viewer_Files.File_Error =>  --  AQ: a file gone, unreadable or too large is reported.
                        Request.Result := Local.Missing;
                  end;
               else
                  Request.Result := Local.Ready;
               end if;
               if Request.Result = Local.Ready then
                  Request.Result := Viewer_Accessibility.Save
                    (Store, Request.Data, To_String (Request.Source), To_String (Request.Target), Request.Fills,
                     Request.Replace, Request.Fixes);
               end if;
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
