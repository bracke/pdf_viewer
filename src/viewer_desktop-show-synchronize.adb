with Viewer_Batch;
with Viewer_Folder_Search;
with Viewer_Archival;
with Pdflib.Archival_Copies;
separate (Viewer_Desktop.Show)
procedure Synchronize is
   T : View renames Tabs (Current);
   Info : constant Snapshot := Inspect (App, T.Id);
   procedure Send (Item : Transfer) is
   begin
      Writer.Start_Work (Item);
      Writer_Busy := True;
   end Send;
   procedure Error (Slot : Natural) is
   begin
      Failed_Slot := Slot;
      Interrupted := Dialog;
      Dialog := Save_Error;
      Message := To_Unbounded_String (Text ("save_failed"));
      Win.Dirty := True;
   end Error;
   --  The marks, fields and changes of Slot are in its file now: drop them and reopen the file's tabs here.
   procedure Forget_Saved (Slot : Positive) is
      Status : Pdflib.Status;
   begin
      States (Slot).Removed := True;
      States (Slot).Data.Entries.Clear;
      States (Slot).Data.Fields.Clear;
      States (Slot).Data.Changes.Clear;
      Local.Forget_History (States (Slot).Data);
      States (Slot).Data.Revision := 0;
      States (Slot).Data.Saved := 0;
      for V of Tabs.all loop
         if V.Id /= 0 and then V.Slot = Slot then
            V.Fills.Clear;
            Viewer_Sessions.Reload (App, V.Id, Inspect (App, V.Id).Repair_Mode, Status);
         end if;
      end loop;
      Win.Dirty := True;
   end Forget_Saved;
   procedure Saved_In_Source (Item : Transfer) is
   begin
      if Item.Result = Local.Ready and then Item.Kind = Write_Pages_In_Place then
         --  The file's pages are as arranged now: the arrangement starts again from them.
         for V of Tabs.all loop
            if V.Id /= 0 and then V.Slot = Item.Slot then
               V.Order.Clear;
               V.Left_Out.Clear;
               V.Blanks.Clear;
               V.Crops.Clear;
               V.Outline_Edit.Clear;
               V.Outline_Edited := False;
               V.Page := 1;
            end if;
         end loop;
      end if;
      if Item.Result = Local.Ready then
         Forget_Saved (Item.Slot);
      end if;
      Message := To_Unbounded_String
        (Text (if Item.Result /= Local.Ready then "export_failed"
               elsif Item.Kind = Write_Pages_In_Place then "pages_saved_in_place" else "saved_in_place"));
   end Saved_In_Source;
   --  The printers are known: the print dialog opens with the default printer chosen, every page,
   --  one copy, the first sheet in the preview, and the earlier choices of sides, marks and layout.
   procedure Printers_Found (Item : Transfer) is
   begin
      Printer_Names := Item.Printers;
      Print_Choice.Printer :=
        (if Length (Item.Other) > 0 then Item.Other
         elsif not Item.Printers.Is_Empty then Item.Printers.First_Element else Null_Unbounded_String);
      Print_Choice.Pages := Null_Unbounded_String;
      Print_Choice.Copies := 1;
      Print_Row := 1;
      Print_Sheet := 1;
      Field := Wide.Null_Unbounded_Wide_Wide_String;
      Message := Null_Unbounded_String;
      Dialog := Print_Setup;
   end Printers_Found;
   --  The PDF/A problems found, each named with the first page it is on, those a copy can fix left out when
   --  Unfixable.
   function Problems
     (Found : Pdflib.Archival_Copies.Report; Part : Pdflib.Archival_Copies.Level; Unfixable : Boolean) return String
   is
      package A renames Pdflib.Archival_Copies;
      Result : Unbounded_String;
   begin
      for P in A.Problem loop
         if Found (P).Count > 0 and then (not Unfixable or else not A.Fixable (P, Part)) then
            if Length (Result) > 0 then
               Append (Result, ", ");
            end if;
            Append (Result, Text ("archival_" & Ada.Characters.Handling.To_Lower (P'Image)));
            if Found (P).First_Page > 0 then
               Append (Result, " (" & Text ("archival_page") & Natural'Image (Found (P).First_Page) & ")");
            end if;
         end if;
      end loop;
      return To_String (Result);
   end Problems;
   --  A PDF/A check done: whether the document meets the level, named first, and else what keeps it from it.
   procedure Archival_Checked (Item : Transfer) is
      package A renames Pdflib.Archival_Copies;
      Level : constant String := Viewer_Archival.Name_Of (Item.Part) & ": ";
   begin
      Message := To_Unbounded_String
        (if Item.Result = Local.Needs_Password then Text ("archival_password")
         elsif Item.Result = Local.Refused then Text ("archival_check_refused")
         elsif Item.Result /= Local.Ready then Text ("archival_check_failed")
         elsif A.Conforms (Item.Archive) then Level & Text ("archival_conforms")
         else Level & Text ("archival_problems") & " " & Problems (Item.Archive, Item.Part, Unfixable => False)
              & ". " & Text (if A.Can_Fix (Item.Archive, Item.Part) then "archival_fixable" else "archival_unfixable"));
   end Archival_Checked;
   --  An accessibility check done: whether the document meets the rules checked, or each problem with its first page.
   procedure Accessibility_Checked (Item : Transfer) is
      package U renames Pdflib.Accessibility;
      Found : Unbounded_String;
   begin
      for P in U.Problem loop
         if Item.Access_Found (P).Count > 0 then
            if Length (Found) > 0 then
               Append (Found, ", ");
            end if;
            Append (Found, Text ("accessibility_" & Ada.Characters.Handling.To_Lower (P'Image)));
            if Item.Access_Found (P).First_Page > 0 then
               Append (Found, " (" & Text ("archival_page") & Natural'Image (Item.Access_Found (P).First_Page) & ")");
            end if;
         end if;
      end loop;
      Message := To_Unbounded_String
        (if Item.Result = Local.Needs_Password then Text ("archival_password")
         elsif Item.Result = Local.Refused then Text ("accessibility_refused")
         elsif Item.Result /= Local.Ready then Text ("accessibility_failed")
         elsif U.Conforms (Item.Access_Found) then "PDF/UA-1: " & Text ("accessibility_conforms")
         else "PDF/UA-1: " & Text ("accessibility_problems") & " " & To_String (Found) & ".");
   end Accessibility_Checked;
   --  The pictures and title of an accessible copy read: its questions start with the language, the interface's
   --  proposed, in the tab that asked while it is still the one shown.
   procedure Figures_Read (Item : Transfer) is
   begin
      if Item.Result /= Local.Ready then
         Message := To_Unbounded_String
           (Text (if Item.Result = Local.Needs_Password then "archival_password"
                  elsif Item.Result = Local.Refused then "accessibility_refused" else "accessibility_failed"));
      elsif Tabs (Current).Slot = Item.Slot and then Dialog = Reading_Page then
         Accessible_Figures := Item.Figures_Found;
         Accessible_Old := Item.Old;
         Accessible_Fixes := Pdflib.Annotation_Copies.No_Fixes;
         Accessible_Step := 0;
         Intent := Item.Fix_Intent;
         Message := Null_Unbounded_String;
         Field := Wide.To_Unbounded_Wide_Wide_String
           (UTF.Decode (if Item.Fix_Intent = Save_Properties then To_String (Item.Old.Title)
                        else To_String (Interface_Language)));
         Caret := Wide.Length (Field);
         Origin := 0;
         Dialog := Export_Path;
      end if;
   end Figures_Read;
   --  A folder search done: its hits listed to open, or why there are none.
   procedure Folder_Searched (Item : Transfer) is
      package F renames Viewer_Folder_Search;
      use type F.Outcome;
      Counts : constant String :=
        Text ("folder_search_searched") & Natural'Image (Item.Covered.Searched)
        & (if Item.Covered.Skipped > 0 then ", " & Text ("folder_search_skipped") & Natural'Image (Item.Covered.Skipped)
            else "")
        & (if Item.Covered.Complete then "" else ". " & Text ("folder_search_partial"));
   begin
      Folder_Found := Item.Hits;
      if Item.Searched = F.No_Folder then
         Message := To_Unbounded_String (Text ("folder_search_no_folder"));
      elsif Item.Searched /= F.Done then
         Message := To_Unbounded_String (Text ("folder_search_failed"));
      elsif Item.Hits.Is_Empty then
         Message := To_Unbounded_String (Text ("folder_search_none") & " " & Counts);
      else
         Message := To_Unbounded_String (Counts);
         --  The list opens over the page, not over a dialog opened meanwhile.
         if Dialog = Reading_Page then
            Mark_Index := 1;
            Dialog := Folder_Hits;
         end if;
      end if;
   end Folder_Searched;
   --  A batch done: how many copies were written, refused and passed over, or why it did not run.
   --  A new PDF of pictures done: opened, or why it was not made.
   procedure Pictures_Written (Item : Transfer) is
      package P renames Viewer_Picture_PDFs;
   begin
      case Item.Pictured is
         when P.Written =>
            Add (To_String (Item.Target));
            Message := To_Unbounded_String (Text ("pictures_saved") & Natural'Image (Item.Picture_Count));
         when P.No_Pictures => Message := To_Unbounded_String (Text ("pictures_none"));
         when P.Bad_Picture =>
            Message := To_Unbounded_String (Text ("pictures_bad") & " " & To_String (Item.Failed_Name));
         when P.Too_Many => Message := To_Unbounded_String (Text ("pictures_too_many"));
         when P.Target_Exists => Message := To_Unbounded_String (Text ("pictures_exists"));
         when P.Target_Refused => Message := To_Unbounded_String (Text ("pictures_refused"));
         when P.Failed => Message := To_Unbounded_String (Text ("export_failed"));
      end case;
   end Pictures_Written;
   procedure Batch_Finished (Item : Transfer) is
      package B renames Viewer_Batch;
      use type B.Outcome;
      Done : B.Summary renames Item.Batch_Done;
   begin
      Message := To_Unbounded_String
        (case Item.Batched is
            when B.No_Folder => Text ("folder_search_no_folder"),
            when B.Bad_Target => Text ("batch_bad_target"),
            when B.Stopped => Text ("batch_failed"),
            when B.Done =>
               Text ("batch_written") & Natural'Image (Done.Written)
               & (if Done.Refused > 0 then ", " & Text ("batch_refused") & Natural'Image (Done.Refused) else "")
               & (if Done.Skipped > 0 then ", " & Text ("batch_skipped") & Natural'Image (Done.Skipped) else "")
               & (if Done.Complete then "" else ". " & Text ("folder_search_partial")));
   end Batch_Finished;
   --  A comparison is done: its changes go to every tab of that document, and the sidebar shows them.
   procedure Compared (Item : Transfer) is
      Count : constant String := Natural'Image (Natural (Item.Changes.Length));
   begin
      if Item.Result = Local.Ready then
         for S of Shells loop
            if S.Live then
               for V of S.Pages.all loop
                  if V.Id /= 0 and then V.Slot = Item.Slot and then V.Source = Item.Source then
                     V.Changes := Item.Changes;
                     V.Compared := Item.Other;
                     V.Row := 1;
                  end if;
               end loop;
            end if;
         end loop;
         if Tabs (Current).Slot = Item.Slot then
            Set_Section (Changes);
         end if;
      end if;
      Message := To_Unbounded_String
        (if Item.Result = Local.Refused then Text ("compare_refused")
         elsif Item.Result /= Local.Ready then Text ("compare_failed")
         elsif Item.Changes.Is_Empty and then Item.Complete then Text ("compare_same")
         elsif Item.Complete then Text ("compare_done") & Count
         else Text ("compare_done") & Count & "  " & Text ("compare_partial"));
   end Compared;
   --  A sound or video made ready: played, or why it cannot be.
   procedure Media_Ready (Item : Transfer) is
      Media : Viewer_Media.Prepared := Item.Media;
   begin
      if Item.Result = Local.Ready then
         Viewer_Players.Start (Player, Media);
         Play_Slot := Item.Slot;
         Play_Source := Item.Source;
         Play_Item := Item.Clip;
         Play_Seen := 0;
         Message := To_Unbounded_String (Text ("media_playing") & "  " & Viewer_Players.Title (Player));
      else
         Viewer_Media.Release (Media);
         Message := To_Unbounded_String (Text (if Item.Result = Local.Refused then "media_refused"
                                               else "media_failed"));
      end if;
   end Media_Ready;
   --  Marks read from a comments file join the document's, as one step to undo, if it is still the same one.
   procedure Comments_Read (Item : Transfer) is
      S : Record_State renames States (Item.Slot);
      Added : Natural := 0;
   begin
      if Item.Result = Local.Ready and then S.Loaded and then S.Data.Digest = Item.Data.Digest then
         Added := Local.Put_All (S.Data, Item.Imported);
         S.Due := Time_First;
      end if;
      Message := To_Unbounded_String
        (if Item.Result /= Local.Ready then Text (if Item.Result = Local.Refused then "comments_import_refused"
                                                  else "export_failed")
         else Text ("comments_imported") & Natural'Image (Added)
              & (if Item.Skipped + (Natural (Item.Imported.Length) - Added) > 0
                 then "  " & Text ("comments_skipped")
                      & Natural'Image (Item.Skipped + Natural (Item.Imported.Length) - Added) else ""));
   end Comments_Read;
   --  A user's write: done, or waiting for an overwrite approval or the document's password.
   --  Whether a write failed because the file of a signature picture among the marks it wrote is gone.
   function Picture_Gone (Item : Transfer) return Boolean is
     (Item.Result not in Local.Ready | Local.Exists | Local.Needs_Password
      and then (for some M of Item.Data.Entries =>
                  Local."=" (M.Kind, Local.Picture)
                  and then not Ada.Directories.Exists (To_String (M.Body_Text))));
   procedure Written (Item : Transfer) is
   begin
      if Picture_Gone (Item) then
         Message := To_Unbounded_String (Text ("signature_missing"));
      elsif Item.Result in Local.Exists | Local.Needs_Password then
         --  Ask, then write again.
         Pending_Write := Item;
         Clear (Entry_Text);
         Dialog := (if Item.Result = Local.Exists then Confirm_Overwrite else Save_Password);
      elsif Item.Kind in Write_In_Place | Write_Pages_In_Place then
         Saved_In_Source (Item);
      elsif Item.Kind in Write_Protected | Write_Unprotected then
         Message := To_Unbounded_String
           (Text (if Item.Result = Local.Ready
                  then (if Item.Kind = Write_Protected then "protected_saved" else "unprotected_saved")
                  elsif Item.Result = Local.Refused then "protect_refused" else "export_failed"));
      elsif Item.Kind = Write_Stamped and then not Item.Stamp.Pictures.Is_Empty then
         Message := To_Unbounded_String
           (Text (if Item.Result = Local.Ready then "picture_saved"
                  elsif Item.Result = Local.Refused then "picture_refused" else "export_failed"));
      elsif Item.Kind = Write_Stamped then
         Message := To_Unbounded_String
           (Text (if Item.Result = Local.Ready then "stamped_saved"
                  elsif Item.Result = Local.Refused then "stamp_refused" else "export_failed"));
      elsif Item.Kind = Write_Comments then
         Message := To_Unbounded_String
           (Text (if Item.Result = Local.Ready then "comments_exported"
                  elsif Item.Result = Local.Refused then "comments_export_refused" else "export_failed"));
      elsif Item.Kind = Read_Comments then
         Comments_Read (Item);
      elsif Item.Kind = Write_Archival then
         Message := To_Unbounded_String
           (if Item.Result = Local.Ready then Viewer_Archival.Name_Of (Item.Part) & ": " & Text ("archival_saved")
            --  Refused for what a copy cannot fix, or for a document that cannot be read at all.
            elsif Item.Result = Local.Refused and then Problems (Item.Archive, Item.Part, Unfixable => True) /= "" then
              Viewer_Archival.Name_Of (Item.Part) & ": " & Text ("archival_refused") & " "
              & Problems (Item.Archive, Item.Part, Unfixable => True)
            elsif Item.Result = Local.Refused then Text ("archival_check_refused")
            else Text ("export_failed"));
      elsif Item.Kind = Write_Accessible then
         Message := To_Unbounded_String
           (Text (if Item.Result = Local.Ready then
                    (case Item.Fix_Intent is when Save_Properties => "properties_saved",
                        when Attach_File => "attached_saved", when Set_Page_Labels => "labels_saved",
                        when Add_Link => "link_saved", when Add_Text_Field .. Add_Signature_Field => "field_saved",
                        when Remove_Attachment => "attachment_removed",
                        when others => "accessible_saved")
                  elsif Item.Result = Local.Missing then "attach_unreadable"
                  elsif Item.Result = Local.Refused
                    and then Item.Fix_Intent in Add_Text_Field .. Add_Signature_Field
                  then
                    "field_refused"
                  elsif Item.Result = Local.Refused then "accessible_copy_refused" else "export_failed"));
      elsif Item.Kind = Write_Summary then
         Message := To_Unbounded_String
           (Text (if Item.Result = Local.Ready then "summary_saved"
                  elsif Item.Result = Local.Refused then "summary_refused" else "export_failed"));
      elsif Item.Kind = Write_Linearized then
         Message := To_Unbounded_String
           (Text (if Item.Result = Local.Ready then "linearized_saved"
                  elsif Item.Result = Local.Refused then "linearized_refused" else "export_failed"));
      elsif Item.Kind = Write_Signed then
         Message := To_Unbounded_String
           (Text (if Item.Result = Local.Ready then "signed"
                  elsif Item.Result = Local.Refused then "sign_refused" else "export_failed"));
      elsif Item.Kind = Print_Job then
         Message := To_Unbounded_String
           (Text (if Item.Result = Local.Ready then "print_sent"
                  elsif Item.Result = Local.Refused then "print_refused" else "print_failed"));
      else
         Message := To_Unbounded_String (Text (if Item.Result = Local.Ready then "exported" else "export_failed"));
      end if;
   end Written;
   procedure Complete (Item : Transfer) is
      procedure Restore_Result is
      begin
         declare
            S : Record_State renames States (Item.Slot);
         begin
            S.Loaded := True;
            S.Blocked := Item.Result not in Local.Ready | Local.Missing | Local.Recovered;
            S.Data := Item.Data;
            if S.Blocked or else Item.Result = Local.Recovered then
               Message := To_Unbounded_String (Text (if S.Blocked then "state_blocked" else "backup"));
            end if;
         end;
      end Restore_Result;
      --  New trusted certificates: check every open document's signatures again.
      procedure Trust_Result is
      begin
         Anchors := Item.Anchors;
         for S of Shells loop
            if S.Live then
               for V of S.Pages.all loop
                  V.Signed_Document := 0;
               end loop;
            end if;
         end loop;
         Message := To_Unbounded_String
           (Text (if Item.Result /= Local.Ready then "trust_failed"
                  elsif Item.Kind = Add_Trust then "trust_added"
                  elsif Item.Kind = Remove_Trust then "trust_removed" else "trust_cleared"));
      end Trust_Result;

   begin
      Win.Dirty := True;
      case Item.Kind is
         when Restore =>
            Restore_Result;
         when Commit =>
            States (Item.Slot).Saving := False;
            if Item.Result = Local.Ready then
               Local.Acknowledge (States (Item.Slot).Data, Item.Data.Revision);
            else
               Error (Item.Slot);
            end if;
         when Preferences =>
            if Item.Result /= Local.Ready then
               Settings_Dirty := True;
               Error (0);
            end if;
         when Add_Trust | Remove_Trust | Clear_Trust =>
            Trust_Result;
         when Write_JSON | Write_MD | Write_PDF | Write_PNG | Write_All_PNG | Write_Text
            | Write_Copy | Write_Attachment | Write_Pages
            | Write_Redacted | Write_Smaller | Write_Flattened | Write_Linearized | Write_Summary | Write_Archival
            | Write_Signed
            | Write_Protected
            | Write_Unprotected
            | Write_In_Place
            | Write_Pages_In_Place | Print_Job | Write_Stamped | Write_Comments | Read_Comments | Write_Accessible =>
            Written (Item);
         when List_Printers => Printers_Found (Item);
         when Compare_Job => Compared (Item);
         when Archival_Job => Archival_Checked (Item);
         when Accessibility_Job => Accessibility_Checked (Item);
         when Figures_Job => Figures_Read (Item);
         when Folder_Search_Job => Folder_Searched (Item);
         when Batch_Job => Batch_Finished (Item);
         when Pictures_Job => Pictures_Written (Item);
         when Media_Job => Media_Ready (Item);
         when Erase =>
            if Item.Result = Local.Ready then
               States (Item.Slot).Removed := True;
               States (Item.Slot).Data.Entries.Clear;
               Local.Forget_History (States (Item.Slot).Data);
               States (Item.Slot).Data.Revision := 0;
               States (Item.Slot).Data.Saved := 0;
               Message := To_Unbounded_String (Text ("deleted"));
            else
               Message := To_Unbounded_String (Text ("save_failed"));
            end if;
         when Startup => raise Program_Error;
      end case;
   end Complete;
   --  Complete a write in the window that asked for it, if it is still open.
   procedure Complete_In_Origin (Item : Transfer) is
      Back : constant Positive := This;
   begin
      if Item.Origin in Shells'Range and then Shells (Item.Origin).Live then
         Switch_To (Item.Origin);
      end if;
      Complete (Item);
      Switch_To (Back);
   end Complete_In_Origin;
   function Used (Slot : Positive) return Boolean is
     (for some S of Shells => S.Live and then (for some V of S.Pages.all => V.Slot = Slot));
   procedure Collect is
   begin
      --  A user's write is queued in the window that runs this first.
      if Queued and then Pending_Write.Origin = 0 then
         Pending_Write.Origin := This;
      end if;
      if Writer_Busy then
         declare
            Item : Transfer;
         begin
            select
               Writer.Finish (Item);
               Writer_Busy := False;
               Writing_Action := False;
               Complete_In_Origin (Item);
               --  Any window may have been waiting for the writer to settle.
               for S of Shells loop
                  if S.Live then
                     S.Shell.Dirty := True;
                  end if;
               end loop;
            else
               null;
            end select;
         end;
      end if;
   end Collect;

   procedure Attach_State is
   begin
      declare
         V : constant Local.Snapshot := Local.Initial (Info);
         Free : Natural := 0;
      begin
         for I in States'Range loop
            if States (I).Data.Digest = V.Digest then
               if States (I).Data.Repair = V.Repair and then States (I).Data.Rebuilt = V.Rebuilt
                 and then States (I).Data.Pages = V.Pages
               then
                  T.Slot := I;
               else
                  Message := To_Unbounded_String (Text ("state_blocked"));
                  T.Restored := True;
                  Free := 0;
               end if;
               exit;
            elsif not Used (I) and then not Dirty (States (I)) and then Free = 0 then
               Free := I;
            end if;
         end loop;
         if T.Slot = 0 and then Free /= 0 then
            T.Slot := Free;
            States (Free) := (Data => V, others => <>);
            Send ((Kind => Restore, Slot => Free, Data => V, others => <>));
         end if;
         --  Without a free slot this runs again on later ticks, so only a
         --  change to the recent list may cause a settings write.
         if Can_Write and then Settings.Writable then
            declare
               Changed : Boolean;
            begin
               Viewer_Settings.Remember (Settings, To_String (T.Source), Changed);
               Settings_Dirty := Settings_Dirty or else Changed;
            end;
         end if;
      end;
   end Attach_State;

   procedure Restore_Position is
   begin
      if Has_State and then not Discarding then
         declare
            S : Record_State renames States (T.Slot);
            P : Local.Position renames S.Data.Place;
         begin
            if not T.Restored then
               T.Restored := True;
               if T.Crops.Is_Empty then
                  T.Crops := Viewer_Page_Copies.Pages_Of (S.Data.Crops);
               elsif S.Data.Crops.Is_Empty and then Local.Put_Crops (S.Data, Viewer_Page_Copies.Runs (T.Crops)) then
                  --  A tab reopened on a new state, such as after saving into the PDF, keeps its crops there.
                  S.Due := Time_First;
               end if;
               for F of S.Data.Fields loop
                  if not T.Fills.Contains (F.Name) then
                     T.Fills.Include (F.Name, F.Value);
                  end if;
               end loop;
               if S.Data.Revision > 0 then
                  T.Page := P.Page;
                  T.Factor := P.Factor;
                  T.Turn := P.Turn;
                  T.Layout := Mode'Val (P.Mode);
                  T.Sizing := Fit_Mode'Val (P.Fit);
                  T.Anchor_Point := P.Anchor;
                  T.Target := (Long_Float (Width) / 2.0, Long_Float (Height) / 2.0);
                  T.Pinned := True;
                  Move_View (App, T.Id);
                  Win.Dirty := True;
               end if;
               --  A page asked for when the tab was opened, such as a folder search's hit, wins over the saved one.
               if T.Wanted in 1 .. Inspect (App, T.Id).Pages then
                  T.Page := T.Wanted;
                  T.Pinned := False;
                  T.X := 0.0;
                  T.Y := 0.0;
                  Move_View (App, T.Id);
                  Win.Dirty := True;
               end if;
               T.Wanted := 0;
            end if;
         end;
      end if;
   end Restore_Position;

   procedure Flush is
   begin
      if not Discarding then
         for I in States'Range loop
            if Dirty (States (I)) and then (Closing or else Exiting or else Clock >= States (I).Due) then
               Send ((Kind => Commit, Slot => I, Data => States (I).Data, others => <>));
               States (I).Saving := True;
               return;
            end if;
         end loop;
         if Settings_Dirty and then (not Preferences_Paused or else Closing or else Exiting) then
            Preferences_Paused := False;
            Send ((Kind => Preferences, Config => Settings, others => <>));
            Settings_Dirty := False;
            return;
         end if;
      end if;
   end Flush;

begin
   if not Persistent then
      return;
   end if;
   Collect;
   if Dialog = Save_Error then
      return;
   end if;
   if not Writer_Busy and then Queued then
      Send (Pending_Write);
      Writing_Action := True;
      Pending_Write := (others => <>);
      Queued := False;
      return;
   end if;
   if Info.Pages > 0 and then not Info.Changed and then T.Slot = 0 and then not T.Restored
     and then not Writer_Busy
   then
      Attach_State;
   end if;
   Restore_Position;
   if not Writer_Busy then
      Flush;
   end if;
   if Writer_Busy then
      return;
   end if;
   if Exiting then
      Done := True;
   elsif Closing and then Closing_Window in 0 | This then
      Closing := False;
      Closing_Window := 0;
      Discarding := True;
      Execute (Close_Tab);
      Discarding := False;
   end if;
end Synchronize;
