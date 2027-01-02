with Pdflib.Annotations;
with Viewer_Archival;
separate (Viewer_Desktop.Show)
procedure Mark_Action (Op : Command) is
   T : View renames Tabs (Current);
   M : Local.Mark;
   --  Ask for the signature picture's path, showing the one chosen before.
   procedure Ask_Signature is
   begin
      Signing := False;
      Intent := Op;
      Field := Wide.To_Unbounded_Wide_Wide_String (UTF.Decode (To_String (Settings.Signature_Picture)));
      Caret := Wide.Length (Field);
      Origin := 0;
      Message := Null_Unbounded_String;
      Dialog := Export_Path;
   end Ask_Signature;
   --  The catalog key naming a note's icon.
   function Icon_Key (Icon : Pdflib.Annotations.Note_Icon) return String is
     ("icon_" & Ada.Characters.Handling.To_Lower (Icon'Image));
   --  Moves the chosen note's icon on, round from the insertion caret to the speech bubble.
   procedure Next_Icon is
      package PA renames Pdflib.Annotations;
      S : Record_State renames States (T.Slot);
      Chosen : Local.Mark := S.Data.Entries (T.Row);
   begin
      Chosen.Icon := (if PA."=" (Chosen.Icon, PA.Insert) or else PA."=" (Chosen.Icon, PA.Other_Icon) then PA.Comment
                      else PA.Note_Icon'Succ (Chosen.Icon));
      if Local.Put (S.Data, Chosen, T.Row) then
         S.Due := Time_First;
         Message := To_Unbounded_String (Text ("note_icon") & " " & Text (Icon_Key (Chosen.Icon)));
      else
         Message := To_Unbounded_String (Text ("limit"));
      end if;
   end Next_Icon;
   --  The catalog key naming a review status.
   function Status_Key (State : Pdflib.Annotations.Review_State) return String is
     (case State is
         when Pdflib.Annotations.Accepted => "status_accepted",
         when Pdflib.Annotations.Rejected => "status_rejected",
         when Pdflib.Annotations.Cancelled => "status_cancelled",
         when Pdflib.Annotations.Completed => "status_completed",
         when others => "status_none");
   --  Moves the chosen comment's review status on: accepted, rejected, cancelled, completed, cleared, and round
   --  again. The status is a reply mark carrying it; the first one is made, later ones change it.
   procedure Set_Status is
      use type Pdflib.Annotations.Review_State;
      package PA renames Pdflib.Annotations;
      S : Record_State renames States (T.Slot);
      Target : Local.Mark;
      Index : Natural := 0;
   begin
      if Panel_Mode = Marks then
         declare
            Chosen : constant Local.Mark := S.Data.Entries (T.Row);
         begin
            if Chosen.State /= PA.No_State then
               --  A status chosen in the list moves on itself.
               Index := T.Row;
            else
               Target := (Kind => Local.Note, Page => Chosen.Page, Anchor => Chosen.Anchor, Color => Chosen.Color,
                          Reply_To => Chosen.Id, others => <>);
            end if;
         end;
      else
         declare
            R : constant Viewer_Details.Row := T.Panel.Entries (Chosen_Annotation);
         begin
            Target := (Kind => Local.Note, Page => T.Panel.Page,
                       Anchor => (R.Bounds.Lower_Left.X, R.Bounds.Upper_Right.Y),
                       Reply_To_Annotation => R.Position, others => <>);
         end;
      end if;
      if Index = 0 then
         --  The status already given to the same comment, the last one when there are several.
         for K in 1 .. S.Data.Entries.Last_Index loop
            declare
               E : constant Local.Mark := S.Data.Entries (K);
            begin
               if E.State /= PA.No_State and then E.Page = Target.Page
                 and then ((Target.Reply_To /= [1 .. 32 => ' '] and then E.Reply_To = Target.Reply_To)
                           or else (Target.Reply_To_Annotation > 0
                                    and then E.Reply_To_Annotation = Target.Reply_To_Annotation))
               then
                  Index := K;
               end if;
            end;
         end loop;
      end if;
      if Index > 0 then
         Target := S.Data.Entries (Index);
         Target.State := (case Target.State is
                             when PA.Accepted => PA.Rejected,
                             when PA.Rejected => PA.Cancelled,
                             when PA.Cancelled => PA.Completed,
                             when PA.Completed => PA.No_Review,
                             when others => PA.Accepted);
      else
         Target.State := PA.Accepted;
      end if;
      Target.Body_Text := To_Unbounded_String (Text (Status_Key (Target.State)));
      if Local.Put (S.Data, Target, Index) then
         S.Due := Time_First;
         Message := To_Unbounded_String (Text ("review_status") & " " & Text (Status_Key (Target.State)));
      else
         Message := To_Unbounded_String (Text ("limit"));
      end if;
   end Set_Status;
   --  Bookmark the page, or highlight the selected text.
   procedure Add_Mark is
      S : Record_State renames States (T.Slot);
   begin
      M.Page := T.Page;
      M.Anchor := Position_Of (T).Anchor;
      if Op = Mark_Text then
         M.Kind := Local.Highlight;
         M.Boxes := T.Reader.Selection.Boxes;
         M.Anchor := M.Boxes.First_Element.Box (1);
         M.Page := M.Boxes.First_Element.Page;
         if Allowed (App, T.Id, Save_Quote) and then Length (T.Reader.Selection.Content) <= 512 then
            M.Quote := T.Reader.Selection.Content;
         end if;
      end if;
      if T.Panel.Page = M.Page and then not S.Data.Encrypted then
         M.Label := T.Panel.Label;
      end if;
      if Local.Put (S.Data, M) then
         S.Due := Time_First;
         Message := To_Unbounded_String (Text ("mark_added"));
      else
         Message := To_Unbounded_String (Text ("limit"));
      end if;
   end Add_Mark;
   --  Save into the PDF at once once the user has agreed for this document, else ask first.
   procedure Save_Or_Ask is
   begin
      if Agreed_Sources.Contains (To_String (T.Source)) then
         Save_Into_Source;
      else
         Dialog := Confirm_Action;
      end if;
   end Save_Or_Ask;
   --  Ask for the page list, proposing the order the thumbnails were dragged into or every page, or for the
   --  other document of a merge.
   procedure Pick_Pages is
      Count : constant Natural := Inspect (App, T.Id).Pages;
   begin
      Pending_Other := Null_Unbounded_String;
      Pending_List := Null_Unbounded_String;
      if Op = Arrange_Pages and then Count > 0 then
         Field := Wide.To_Unbounded_Wide_Wide_String
           (UTF.Decode (if Natural (T.Order.Length) = Count or else not T.Left_Out.Is_Empty
                           or else not T.Blanks.Is_Empty
                        then Viewer_Page_Copies.Image (Viewer_Page_Copies.Kept (T.Order, Count, T.Left_Out, T.Blanks))
                        else Viewer_Page_Copies.All_Pages (Count)));
         Caret := Wide.Length (Field);
      elsif Op = Split_PDF and then Count > 0 then
         Field := Wide.To_Unbounded_Wide_Wide_String (UTF.Decode (Viewer_Page_Copies.Halves (Count)));
         Caret := Wide.Length (Field);
      end if;
      Dialog := Pick_Input;
   end Pick_Pages;
begin
   Intent := Op;
   Pen.Boxing := False;
   Mark_Index := 1;
   Finding := False;
   Editing := 0;
   Origin := 0;
   Caret := 0;
   Field := Wide.Null_Unbounded_Wide_Wide_String;
   case Op is
      when Bookmark_Page | Mark_Text => Add_Mark;
      when Add_Note => Dialog := Edit_Note;
      when Set_Review_Status => Set_Status;
      when Set_Note_Icon => Next_Icon;
      when Sort_Comments =>
         T.Comment_Sort := (if T.Comment_Sort = Comment_Order'Last then Comment_Order'First
                            else Comment_Order'Succ (T.Comment_Sort));
         T.Row := 1;
         if Panel_Mode not in Details | Annotations then
            Set_Section (Annotations);
         end if;
         Message := To_Unbounded_String
           (Text ("comments_sorted") & " " & Text (Ada.Characters.Handling.To_Lower (T.Comment_Sort'Image)));
      when Filter_Comments =>
         --  The filter in force, to be changed or emptied in the dialog.
         Intent := Filter_Comments;
         Field := Wide.To_Unbounded_Wide_Wide_String (UTF.Decode (To_String (T.Comment_Filter)));
         Caret := Wide.Length (Field);
         Origin := 0;
         Message := Null_Unbounded_String;
         Dialog := Export_Path;
      when Reply_Comment =>
         --  The reply goes where what it answers is: a local note, or the top left of the document's comment.
         if Panel_Mode = Marks then
            declare
               Parent : constant Local.Mark := States (T.Slot).Data.Entries (T.Row);
            begin
               Replying := (Kind => Local.Note, Page => Parent.Page, Anchor => Parent.Anchor, Color => Parent.Color,
                            Reply_To => Parent.Id, others => <>);
            end;
         else
            declare
               R : constant Viewer_Details.Row := T.Panel.Entries (Chosen_Annotation);
            begin
               Replying := (Kind => Local.Note, Page => T.Panel.Page,
                            Anchor => (R.Bounds.Lower_Left.X, R.Bounds.Upper_Right.Y),
                            Reply_To_Annotation => R.Position, others => <>);
            end;
         end if;
         Dialog := Edit_Note;
      when Browse_Marks => Dialog := Mark_List;
      when Recent_Files => Dialog := Recent_List;
      when Clear_Recent | Reset_Marks | Forget_State | Forget_Trust => Dialog := Confirm_Action;
      when Export_JSON | Export_MD | Export_PDF | Export_Page | Export_All_Pages | Export_Text | Save_Copy
         | Trust_Certificate =>
         Dialog := Export_Path;
      when Save_Attachment => Save_File (Chosen_File, Chosen_Name);
      when Arrange_Pages | Merge_PDF | Split_PDF => Pick_Pages;
      when Save_In_Place => Save_Or_Ask;
      when Save_Pages_In_Place .. Remove_Redactions => Page_Edit (Op);
      when Save_Redacted .. Save_Archival => Dialog := Export_Path;
      when Batch_Copies =>
         --  The folder first, then the folder for the copies, then the kind of copy.
         Intent := Batch_Copies;
         Pending_Other := Null_Unbounded_String;
         Batch_Target := Null_Unbounded_String;
         Field := Wide.Null_Unbounded_Wide_Wide_String;
         Caret := 0;
         Origin := 0;
         Dialog := Pick_Input;
      when Attach_File | Set_Page_Labels | Remove_Attachment =>
         --  Asked in turn: the file and its description, or the label ranges; then the new PDF. Leaving out a file
         --  asks for the new PDF only.
         Intent := Op;
         Accessible_Fixes := Pdflib.Annotation_Copies.No_Fixes;
         if Op = Remove_Attachment then
            Accessible_Fixes.Remove_Attachments.Append (Chosen_Exact_Name);
         end if;
         Accessible_Step := 0;
         Pending_Other := Null_Unbounded_String;
         Field := Wide.Null_Unbounded_Wide_Wide_String;
         Caret := 0;
         Origin := 0;
         Message := Null_Unbounded_String;
         Dialog := Export_Path;
      when Add_Link =>
         if not T.Reader.Selection.Boxes.Is_Empty then
            --  The link covers the selected text on its first page.
            declare
               Boxes : Viewer_Text.Regions.Vector renames T.Reader.Selection.Boxes;
               Page : constant Positive := Boxes.First_Element.Page;
               Area : Pdflib.Geometry.Rectangle := (Boxes.First_Element.Box (1), Boxes.First_Element.Box (1));
            begin
               for B of Boxes loop
                  if B.Page = Page then
                     for P of B.Box loop
                        Area.Lower_Left := (Long_Float'Min (Area.Lower_Left.X, P.X),
                                            Long_Float'Min (Area.Lower_Left.Y, P.Y));
                        Area.Upper_Right := (Long_Float'Max (Area.Upper_Right.X, P.X),
                                             Long_Float'Max (Area.Upper_Right.Y, P.Y));
                     end loop;
                  end if;
               end loop;
               Area_For := For_Link;
               Start_Link (Page, Area);
            end;
         else
            --  Without selected text, two clicks give the link's area on a page (Crop_Click).
            Linking := not Linking;
            Area_For := For_Link;
            Signing := False;
            Cropping := False;
            Redacting := False;
            Placing := False;
            Crop_Points := 0;
            Measuring := False;
            Message := To_Unbounded_String (Text (if Linking then "link_area_hint" else "link_area_off"));
         end if;
      when Add_Text_Field | Add_Check_Box | Add_Radio_Button | Add_Drop_Down | Add_Signature_Field =>
         --  Two clicks give the new field's area on a page (Crop_Click).
         Linking := not (Linking and then Area_For = Area_Of (Op));
         Adding_Button := False;
         Area_For := Area_Of (Op);
         Signing := False;
         Cropping := False;
         Redacting := False;
         Placing := False;
         Crop_Points := 0;
         Measuring := False;
         Message := To_Unbounded_String (Text (if Linking then "field_area_hint" else "field_area_off"));
      when Pictures_To_PDF =>
         --  The pictures first, then the new PDF, then the paper.
         Intent := Pictures_To_PDF;
         Pending_Other := Null_Unbounded_String;
         Batch_Target := Null_Unbounded_String;
         Field := Wide.Null_Unbounded_Wide_Wide_String;
         Caret := 0;
         Origin := 0;
         Dialog := Pick_Input;
      when Search_Folder =>
         --  The folder first, then the text.
         Intent := Search_Folder;
         Pending_Other := Null_Unbounded_String;
         Field := Wide.Null_Unbounded_Wide_Wide_String;
         Caret := 0;
         Origin := 0;
         Dialog := Pick_Input;
      when Check_Archival =>
         Pending_Write := (Kind => Archival_Job, Slot => T.Slot, Source => T.Source, Data => States (T.Slot).Data,
                           Part => Viewer_Archival.Level_Of (Settings.Archival_Level),
                           others => <>);
         Queued := True;
         Message := To_Unbounded_String (Text ("archival_checking"));
      when Check_Accessibility =>
         Pending_Write := (Kind => Accessibility_Job, Slot => T.Slot, Source => T.Source, Data => States (T.Slot).Data,
                           others => <>);
         Queued := True;
         Message := To_Unbounded_String (Text ("accessibility_checking"));
      when Save_Accessible =>
         --  The pictures and the title are read first, off this task; the answers are asked for when they are in.
         Pending_Write := (Kind => Figures_Job, Slot => T.Slot, Source => T.Source, Data => States (T.Slot).Data,
                           others => <>);
         Queued := True;
         Message := To_Unbounded_String (Text ("accessible_reading"));
      when Save_Properties =>
         --  The properties are read first, off this task, to be changed one at a time.
         Pending_Write := (Kind => Figures_Job, Slot => T.Slot, Source => T.Source, Data => States (T.Slot).Data,
                           Fix_Intent => Save_Properties, others => <>);
         Queued := True;
         Message := To_Unbounded_String (Text ("accessible_reading"));
      when Sign_Copy =>
         --  The key file first, then the new PDF; a password held from before is not the key file's.
         Pending_Other := Null_Unbounded_String;
         Viewer_Copies.Save_Key.Drop;
         Viewer_Copies.Document_Key.Drop;
         Dialog := Export_Path;
      when Protect_Copy | Unprotect_Copy =>
         --  The new PDF first, then, for a protected one, its passwords.
         Pending_Other := Null_Unbounded_String;
         Viewer_Copies.New_Key.Drop;
         Viewer_Copies.New_Owner_Key.Drop;
         Dialog := Export_Path;
      when Sign_With_Picture =>
         --  With a signature picture that is there, the next click on a page places it (Crop_Click); without
         --  one, the picture is asked for first, then placing starts.
         if Signing then
            Signing := False;
            Message := To_Unbounded_String (Text ("signature_off"));
         elsif Length (Settings.Signature_Picture) > 0
           and then Ada.Directories.Exists (To_String (Settings.Signature_Picture))
         then
            Start_Signing;
         else
            Ask_Signature;
         end if;
      when Choose_Signature => Ask_Signature;
      when Draw_Signature =>
         --  The ink pen draws the signature; Enter keeps it (Finish_Sketch), and the command again stops.
         if Sketching then
            Sketching := False;
            Pen.Active := False;
            Win.Pen := False;
            Message := To_Unbounded_String (Text ("signature_draw_off"));
         else
            Signing := False;
            Sketching := True;
            Sketch_Before := States (T.Slot).Data.Entries;
            Pen := (Active => True, Tool => Local.Ink, Color => Pen.Color, Width => Pen.Width,
                    Stamp_Text => Pen.Stamp_Text, others => <>);
            Win.Pen := True;
            Message := To_Unbounded_String (Text ("signature_draw_hint"));
         end if;
      when Type_Signature => Dialog := Export_Path;
      when Stamp_Picture =>
         --  Two clicks give the picture's box on a page (Crop_Click), then the picture file and the new PDF.
         Placing := not Placing;
         Linking := False;
         Signing := False;
         Cropping := False;
         Redacting := False;
         Crop_Points := 0;
         Measuring := False;
         Message := To_Unbounded_String (Text (if Placing then "stamp_picture_place" else "stamp_picture_off"));
      when Stamp_Footer .. Stamp_Bates =>
         --  The text first, then the new PDF.
         Pending_Other := Null_Unbounded_String;
         Field := Wide.To_Unbounded_Wide_Wide_String
           (UTF.Decode (case Op is
                           when Stamp_Footer => Text ("stamp_footer_default"),
                           when Stamp_Header => Ada.Directories.Base_Name (To_String (Tabs (Current).Source)),
                           when Stamp_Watermark => Text ("stamp_watermark_default"),
                           when others => "000001"));
         Caret := Wide.Length (Field);
         Dialog := Export_Path;
      when Export_Comments | Import_Comments => Dialog := Export_Path;
      when Trusted_List => Dialog := Trust_List;
      when Edit_Annotation .. Recolour_Annotation => Annotation_Action (Op);
      when others => raise Program_Error;
   end case;
end Mark_Action;
