separate (Viewer_Desktop.Show)
procedure Handle_Dialog (E : Event) is
   T : View renames Tabs (Current);
   Key : constant K.Key := E.Key;
   function Input_Value return String is (UTF.Encode (Wide.To_Wide_Wide_String (Field)));
   procedure Finish is
   begin
      if Dialog = Save_Error then
         Dialog := Interrupted;
         Interrupted := Reading_Page;
         Message := Null_Unbounded_String;
         return;
      end if;
      Dialog := Reading_Page;
      Field := Wide.Null_Unbounded_Wide_Wide_String;
      Finding := False;
   end Finish;
   --  Esc leaves the marks list's find first, then the dialog.
   procedure Leave_Dialog is
   begin
      if Dialog = Mark_List and then (Finding or else Wide.Length (Field) > 0) then
         Finding := False;
         Field := Wide.Null_Unbounded_Wide_Wide_String;
         Mark_Index := 1;
      else
         Pending_Write := (others => <>);
         Viewer_Copies.Save_Key.Drop;
         Viewer_Copies.Document_Key.Drop;
         Viewer_Copies.New_Key.Drop;
         Viewer_Copies.New_Owner_Key.Drop;
         Clear (Entry_Text);
         Finish;
      end if;
   end Leave_Dialog;
   --  The print dialog's rows: printer, pages, copies, sides and marks. Up and Down choose a row,
   --  Left and Right change it, the page list is typed, and Enter prints.
   procedure Print_Key is separate;
   --  The password of a document to save into: Enter hands it to the save and writes again.
   procedure Password_Key is
   begin
      case Key is
         when K.Escape => Leave_Dialog;
         when K.Enter =>
            if Asks_Document_Password then
               Viewer_Copies.Document_Key.Hold (Entry_Text);
            else
               Viewer_Copies.Save_Key.Hold (Entry_Text);
            end if;
            Pending_Write.Result := Local.Missing;
            Queued := True;
            Finish;
         when K.Backspace => Backspace (Entry_Text);
         when others => Type_Character (Entry_Text, E.Char);
      end case;
   end Password_Key;
   --  The passwords of a protected copy: the one that opens it, then the one that changes its permissions.
   --  Either may be empty, not both; Enter on the second writes the copy.
   procedure New_Password_Key is
   begin
      case Key is
         when K.Escape => Leave_Dialog;
         when K.Enter =>
            if not Owner_Step then
               Opening_Blank := Length (Entry_Text) = 0;
               Viewer_Copies.New_Key.Hold (Entry_Text);
               Owner_Step := True;
            elsif Opening_Blank and then Length (Entry_Text) = 0 then
               Message := To_Unbounded_String (Text ("protect_empty"));
               Viewer_Copies.New_Key.Drop;
               Owner_Step := False;
            else
               Viewer_Copies.New_Owner_Key.Hold (Entry_Text);
               Pending_Write := (Kind => Write_Protected, Slot => Tabs (Current).Slot, Source => Tabs (Current).Source,
                                 Target => Pending_Other, Data => States (Tabs (Current).Slot).Data, others => <>);
               Owner_Step := False;
               Queued := True;
               Finish;
            end if;
         when K.Backspace => Backspace (Entry_Text);
         when others => Type_Character (Entry_Text, E.Char);
      end case;
   end New_Password_Key;
   --  Trust a certificate file, or stop trusting all, on the writer task.
   procedure Trust_Dialog is
   begin
      if Key /= K.Enter then
         if Dialog = Export_Path then
            Edit (Field, E, 4096);
         end if;
      elsif Dialog = Confirm_Action or else Wide.Length (Field) > 0 then
         Pending_Write := (if Dialog = Confirm_Action then (Kind => Clear_Trust, others => <>)
                           else (Kind => Add_Trust, Source => To_Unbounded_String (Input_Value), others => <>));
         Queued := True;
         Finish;
      end if;
   end Trust_Dialog;
   procedure Move (Last : Natural) is
   begin
      if Key = K.Up then
         Mark_Index := Integer'Max (1, Mark_Index - 1);
      elsif Key = K.Down then
         Mark_Index := Integer'Max (1, Integer'Min (Last, Mark_Index + 1));
      end if;
   end Move;
   --  Choose a trusted certificate; Delete stops trusting it.
   procedure Remove_Trusted is
   begin
      Move (Anchors.Last_Index);
      if Key = K.Delete and then Can_Write and then Mark_Index <= Anchors.Last_Index then
         Pending_Write := (Kind => Remove_Trust, others => <>);
         Pending_Write.Anchors.Append (Anchors (Mark_Index));
         Queued := True;
         Mark_Index := Integer'Max (1, Mark_Index - 1);
      end if;
   end Remove_Trusted;

   procedure Resolve_Save is
   begin
      if Key = K.Escape then
         Exiting := False;
         Closing := False;
         if Failed_Slot = 0 then
            Preferences_Paused := True;
         else
            States (Failed_Slot).Due := Time_Last;
         end if;
         Finish;
      elsif Key = K.D then
         if Failed_Slot = 0 then
            Settings_Dirty := False;
         else
            if T.Slot = Failed_Slot then
               Interrupted := Reading_Page;
               Pending_Write := (others => <>);
               Queued := False;
            end if;
            --  Forget only the failed revision. Tabs sharing this digest must
            --  reload from disk before further changes can be accepted.
            for Tab of Tabs.all loop
               if Tab.Slot = Failed_Slot then
                  Tab.Slot := 0;
                  Tab.Restored := False;
               end if;
            end loop;
            States (Failed_Slot) := (others => <>);
         end if;
         Finish;
      elsif Key = K.R then
         if Failed_Slot = 0 then
            Preferences_Paused := False;
         else
            States (Failed_Slot).Due := Time_First;
         end if;
         Finish;
      end if;
   end Resolve_Save;

   procedure Assign_Key is
   begin
      Move (Edit_Keys'Last);
      declare
         A : Config.Action renames Edit_Keys (Mark_Index);
      begin
         if Key = K.Delete then
            A := Config.Unassigned;
         elsif Key = K.Right then
            A := (if A = Config.Action'Last then Config.Action'First else Config.Action'Succ (A));
         elsif Key = K.Left then
            A := (if A = Config.Action'First then Config.Action'Last else Config.Action'Pred (A));
         elsif Key = K.Enter then
            for I in Edit_Keys'Range loop
               if Edit_Keys (I) /= Config.Unassigned
                 and then (for some J in 1 .. I - 1 => Edit_Keys (I) = Edit_Keys (J))
               then
                  Message := To_Unbounded_String (Text ("duplicate_key"));
                  return;
               end if;
            end loop;
            Settings.Bindings := Edit_Keys;
            Settings_Dirty := Can_Write and then Settings.Writable;
            Message := Null_Unbounded_String;
            Finish;
         end if;
      end;
   end Assign_Key;

   procedure Open_Recent is
   begin
      Move (Settings.Recent.Last_Index);
      if Key = K.Delete and then Can_Write and then Settings.Writable
        and then Mark_Index <= Settings.Recent.Last_Index
      then
         Pending_Recent := To_Unbounded_String (Settings.Recent (Mark_Index));
         Intent := Recent_Files;
         Dialog := Confirm_Action;
      elsif Key = K.Enter and then Mark_Index <= Settings.Recent.Last_Index then
         Add (Settings.Recent (Mark_Index));
         Finish;
      end if;
   end Open_Recent;

   procedure Remove_Recent is
   begin
      if Key = K.Enter then
         declare
            Index : constant Natural := Settings.Recent.Find_Index (To_String (Pending_Recent));
         begin
            if Index /= 0 then
               Settings.Recent.Delete (Index);
               Settings_Dirty := True;
            end if;
         end;
         Finish;
      end if;
   end Remove_Recent;

   --  Keep the value of the fill dialog in the tab.
   procedure Fill_Field is
      procedure Keep (Value : String) is
      begin
         Keep_Field (T, Filling.Field_Name, To_Unbounded_String (Value));
         Finish;
      end Keep;
   begin
      if Dialog = Fill_Choice then
         Move (Choice_Count (Filling));
         if Key = K.Enter and then Mark_Index <= Choice_Count (Filling) then
            Keep (Choice (Filling, Mark_Index, Export => True));
         end if;
      elsif Key = K.Enter then
         if Filling.Max_Length > 0 and then Wide.Length (Field) > Filling.Max_Length then
            Message := To_Unbounded_String (Text ("limit"));
         else
            Keep (Input_Value);
         end if;
      else
         Edit (Field, E, 4096);
      end if;
   end Fill_Field;

   procedure Document_Dialog is
      S : Record_State renames States (T.Slot);
      V : Local.Snapshot renames S.Data;
      --  Ctrl+F types into the find field, which lists only the marks holding its text; Enter or Down ends
      --  typing. Editing or removing a found mark leaves the find, so Mark_Index names the mark itself.
      --  Type into the find field, or start typing; False when the key is for the list.
      function Find_Input return Boolean is
      begin
         if Finding then
            if Key = K.Enter or else Key = K.Down then
               Finding := False;
            else
               Edit (Field, E, 200);
               Mark_Index := 1;
            end if;
         elsif E.Primary and then Key = K.F then
            Finding := True;
         else
            return False;
         end if;
         return True;
      end Find_Input;

      procedure Manage_Mark is
         Filter : constant String := Input_Value;
         Count : constant Natural := Local.Listed_Count (V.Entries, Filter);
         Index : Positive;
      begin
         if Find_Input then
            return;
         end if;
         Move (Count);
         if Mark_Index <= Count then
            Index := Local.Listed (V.Entries, Filter, Mark_Index);
            declare
               M : Local.Mark := V.Entries (Index);
            begin
               if Key = K.Enter then
                  Jump (M.Page);
                  T.Anchor_Point := M.Anchor;
                  T.Target := (Long_Float (Width) / 2.0, Long_Float (Height) / 2.0);
                  T.Pinned := True;
                  Finish;
               elsif Key = K.C and then not E.Primary and then Can_Edit then
                  M.Color := (M.Color + 1) mod 6;
                  if Local.Put (V, M, Index) then
                     S.Due := Time_First;
                     Message := To_Unbounded_String (Color_Name (M.Color));
                  else
                     Message := To_Unbounded_String (Text ("limit"));
                  end if;
               elsif Key = K.E and then Can_Edit then
                  Field := Wide.To_Unbounded_Wide_Wide_String (UTF.Decode (To_String (M.Body_Text)));
                  Caret := Wide.Length (Field);
                  Origin := Caret;
                  Editing := Index;
                  Dialog := Edit_Note;
               elsif Key = K.Delete and then Can_Edit then
                  Field := Wide.Null_Unbounded_Wide_Wide_String;
                  Mark_Index := Index;
                  Intent := Browse_Marks;
                  Dialog := Confirm_Action;
               end if;
            end;
         end if;
      end Manage_Mark;

      --  Compare the document with the PDF whose path was typed, on the writer task.
      procedure Queue_Compare is
      begin
         Pending_Write := (Kind => Compare_Job, Slot => T.Slot, Source => T.Source,
                           Other => To_Unbounded_String (Input_Value), Data => V,
                           Permitted => Allowed (App, T.Id, Search_Page), others => <>);
         Queued := True;
         Finish;
         Message := To_Unbounded_String (Text ("comparing"));
      end Queue_Compare;

      --  The page list, or the other document of a merge and then its page list; then the path of the new PDF.
      procedure Pick_Key is
         Count : constant Natural := Inspect (App, T.Id).Pages;
         Merge_List : constant Boolean := Intent = Merge_PDF and then Length (Pending_Other) > 0;

         --  Whether the typed page list does not read.
         function List_Invalid return Boolean is
            Entries : Viewer_Page_Copies.Entry_Vectors.Vector;
         begin
            if Intent = Arrange_Pages then
               return Count = 0 or else not Viewer_Page_Copies.Parse (Input_Value, Count, Pending_Pages);
            elsif Intent = Split_PDF then
               return Count = 0 or else not Viewer_Page_Copies.Parse_Parts (Input_Value, Count, Pending_Parts);
            end if;
            return Merge_List and then (Count = 0 or else not Viewer_Page_Copies.Read (Input_Value, Count, True,
                                                                                     Entries));
         end List_Invalid;
      begin
         if Key /= K.Enter then
            Edit (Field, E, 4096);
         elsif Intent = Compare_Documents then
            if Wide.Length (Field) > 0 then
               Queue_Compare;
            end if;
         elsif List_Invalid then
            Message := To_Unbounded_String (Text ("page_list_invalid"));
         elsif Intent = Merge_PDF and then not Merge_List and then Wide.Length (Field) > 0 and then Count > 0 then
            Pending_Other := To_Unbounded_String (Input_Value);
            Field := Wide.To_Unbounded_Wide_Wide_String
              (UTF.Decode (Viewer_Page_Copies.All_Pages (Count) & ", 2:1-"));
            Caret := Wide.Length (Field);
         elsif Wide.Length (Field) > 0 then
            Pending_List := (if Merge_List then To_Unbounded_String (Input_Value) else Null_Unbounded_String);
            if Intent /= Merge_PDF then
               Pending_Other := Null_Unbounded_String;
            end if;
            Field := Wide.Null_Unbounded_Wide_Wide_String;
            Caret := 0;
            Dialog := Export_Path;
         end if;
      end Pick_Key;

      --  What a stamped copy puts on its pages: the text chosen first, or for Bates numbers the first number,
      --  whose digits give the numbers' width.
      function Stamp_Of return Pdflib.Page_Copies.Stamping is
         Chosen : constant Wide.Unbounded_Wide_Wide_String :=
           Wide.To_Unbounded_Wide_Wide_String (UTF.Decode (To_String (Pending_Other)));
         Copy : Pdflib.Page_Copies.Stamping;
         subtype Stamp is Pdflib.Page_Copies.Page_Stamp;
         package P renames Pdflib.Page_Copies;
      begin
         case Intent is
            when Stamp_Footer => Copy.Stamps.Append (Stamp'(Text => Chosen, others => <>));
            when Stamp_Header => Copy.Stamps.Append (Stamp'(Text => Chosen, Place => P.Top_Center, others => <>));
            when Stamp_Watermark =>
               Copy.Stamps.Append (Stamp'(Text => Chosen, Place => P.Across, Size => 0.0, Gray => 0.5, Opacity => 0.3));
            when Stamp_Bates =>
               Copy.Stamps.Append (Stamp'(Text => Wide.To_Unbounded_Wide_Wide_String ("{bates}"),
                                          Place => P.Bottom_Right, others => <>));
               Copy.Bates_Start := Long_Long_Integer'Value (To_String (Pending_Other));
               Copy.Bates_Digits := Length (Pending_Other);
            when Stamp_Picture =>
               --  The picture's bytes are read off the window's thread, as the copy is written (Export_File).
               Copy.Pictures.Append
                 (P.Page_Picture'(Page => (if Place_Every then 0 else Place_Page), X => Place_Box.Lower_Left.X,
                                  Y => Place_Box.Lower_Left.Y,
                                  Width => Geometry.Width (Place_Box), Height => Geometry.Height (Place_Box),
                                  Opacity => 1.0, others => <>));
            when others => null;
         end case;
         return Copy;
      end Stamp_Of;
      --  A Bates number of digits only, as many as a Bates number has at most.
      function Is_Bates_Number (Item : String) return Boolean is
        (Item'Length in Pdflib.Page_Copies.Bates_Width and then (for all C of Item => C in '0' .. '9'));
      procedure Queue_Export is
      begin
         Pending_Write := (Kind => (case Intent is when Export_JSON => Write_JSON, when Export_PDF => Write_PDF,
                                    when Export_Page => Write_PNG, when Export_All_Pages => Write_All_PNG,
                                    when Export_Text => Write_Text, when Save_Copy => Write_Copy,
                                    when Arrange_Pages | Merge_PDF | Split_PDF => Write_Pages,
                                    when Save_Redacted => Write_Redacted,
                                    when Save_Smaller | Save_Smaller_Lossless => Write_Smaller,
                                    when Save_Flattened => Write_Flattened,
                                    when Save_Linearized => Write_Linearized,
                                    when Sign_Copy => Write_Signed, when Unprotect_Copy => Write_Unprotected,
                                    when Stamp_Footer .. Stamp_Picture => Write_Stamped,
                                    when Export_Comments => Write_Comments, when Import_Comments => Read_Comments,
                                    when Save_Attachment => Write_Attachment, when others => Write_MD),
                           Slot => T.Slot, Page => (if Intent = Save_Attachment then Mark_Index else T.Page),
                           DPI => Settings.Image_DPI,
                           Fills => Fill_List (T), Source => T.Source,
                           Target => To_Unbounded_String (Input_Value),
                           Extension => To_Unbounded_String
                             (if Intent = Save_Attachment then To_String (Saved_Extension) else ""),
                           Data => V, Permitted => Allowed (App, T.Id, Export_Text),
                           Choices => (if Intent = Arrange_Pages then Pending_Pages
                                       else Pdflib.Page_Copies.Choice_Vectors.Empty_Vector),
                           Parts => (if Intent = Split_PDF then Pending_Parts
                                     else Viewer_Page_Copies.Part_Vectors.Empty_Vector),
                           Other => Pending_Other, List => Pending_List, Crops => T.Crops,
                           Other_Crops => Crops_Of (To_String (Pending_Other)),
                           Outline => T.Outline_Edit, Outline_Edited => T.Outline_Edited, Areas => T.Redactions,
                           Keep_Images => Intent = Save_Smaller_Lossless, Stamp => Stamp_Of,
                           Layers => Viewer_Layers.Choices (T.Layers), others => <>);
         Queued := True;
         Finish;
      end Queue_Export;

      --  Keep the annotation's new text from the note dialog.
      procedure Keep_Annotation_Text is
      begin
         Annotating.Retexted := True;
         Annotating.Body_Text := To_Unbounded_String (Input_Value);
         if Can_Edit and then Local.Put_Change (V, Annotating) then
            S.Due := Time_First;
            Message := To_Unbounded_String (Text ("annotation_retexted"));
            Finish;
         else
            Message := To_Unbounded_String (Text ("limit"));
         end if;
      end Keep_Annotation_Text;

      procedure Accept_Field is
      begin
         if Key = K.Enter and then (Wide.Length (Field) > 0 or else Editing > 0) then
            if Dialog = Edit_Note and then Can_Edit then
               declare
                  M : Local.Mark := (if Editing > 0 then V.Entries (Editing)
                                     elsif Pen.Boxing then
                                       (Kind => (if Pen.Tool = Local.Stamp then Local.Stamp else Local.Text_Box),
                                        Page => Pen.Box_Page,
                                        Anchor => Pen.Points.First_Element, Color => Pen.Color, Width => Pen.Width,
                                        Strokes => Local.Stroke_Lists.To_Vector (Pen.Points, 1), others => <>)
                                     else (Kind => Local.Note, Page => T.Page, Anchor => Position_Of (T).Anchor,
                                           others => <>));
               begin
                  if T.Panel.Page = M.Page and then not V.Encrypted then
                     M.Label := T.Panel.Label;
                  end if;
                  M.Body_Text := To_Unbounded_String (Input_Value);
                  if Pen.Boxing and then M.Kind = Local.Stamp then
                     Pen.Stamp_Text := M.Body_Text;
                  end if;
                  if Local.Put (V, M, Editing) then
                     S.Due := Time_First;
                     Finish;
                  else
                     Message := To_Unbounded_String (Text ("limit"));
                  end if;
               end;
            elsif Dialog = Export_Path and then Intent = Sign_Copy and then Length (Pending_Other) = 0 then
               --  The key file is chosen; now the new PDF.
               Pending_Other := To_Unbounded_String (Input_Value);
               Field := Wide.Null_Unbounded_Wide_Wide_String;
               Caret := 0;
               Origin := 0;
            elsif Dialog = Export_Path and then Intent in Stamp_Footer .. Stamp_Picture
              and then Length (Pending_Other) = 0
            then
               --  The text is chosen; now the new PDF.
               if Intent = Stamp_Bates and then not Is_Bates_Number (Input_Value) then
                  Message := To_Unbounded_String (Text ("stamp_bates_refused"));
               elsif Intent = Stamp_Picture
                 and then not (Ada.Directories.Exists (Input_Value)
                               and then Ada.Directories."=" (Ada.Directories.Kind (Input_Value),
                                                             Ada.Directories.Ordinary_File))
               then
                  Message := To_Unbounded_String (Text ("stamp_picture_missing"));
               else
                  Pending_Other := To_Unbounded_String (Input_Value);
                  Field := Wide.Null_Unbounded_Wide_Wide_String;
                  Caret := 0;
                  Origin := 0;
               end if;
            elsif Dialog = Export_Path and then Intent = Protect_Copy then
               --  The new PDF is chosen; now its passwords.
               Pending_Other := To_Unbounded_String (Input_Value);
               Clear (Entry_Text);
               Owner_Step := False;
               Dialog := New_Password;
            elsif Dialog = Export_Path then
               Queue_Export;
            end if;
         else
            Edit (Field, E, 4096);
         end if;
      end Accept_Field;

      --  The note dialog edits an annotation's text when changing one, else a mark or a path.
      procedure Field_Key is
      begin
         if Dialog = Edit_Note and then Intent = Edit_Annotation then
            if Key = K.Enter then
               Keep_Annotation_Text;
            else
               Edit (Field, E, 4096);
            end if;
         elsif Dialog = Edit_Note and then Intent in Add_Outline_Entry | Rename_Outline_Entry then
            if Key = K.Enter then
               Keep_Outline_Title (Input_Value);
            else
               Edit (Field, E, 4096);
            end if;
         else
            Accept_Field;
         end if;
      end Field_Key;

      procedure Confirm_Change is
      begin
         if Key = K.Enter and then Intent in Save_In_Place .. Save_Pages_In_Place then
            Save_Into_Source;
         elsif Key = K.Enter and then Can_Edit then
            if Intent = Forget_State then
               Pending_Write := (Kind => Erase, Slot => T.Slot, Data => V, others => <>);
               Queued := True;
            elsif Intent = Reset_Marks then
               Local.Clear_Marks (V);
            else
               Local.Remove (V, Mark_Index);
            end if;
            S.Due := Time_First;
            Finish;
         end if;
      end Confirm_Change;

   begin
      case Dialog is
         when Mark_List => Manage_Mark;
         when Edit_Note | Export_Path => Field_Key;
         when Pick_Input => Pick_Key;
         when Confirm_Action => Confirm_Change;
         when Confirm_Overwrite =>
            if Key = K.Enter and then Pending_Write.Data.Digest = V.Digest
              and then (Pending_Write.Kind in Write_Copy | Write_Pages | Write_Redacted | Write_Smaller
                          | Write_Flattened | Write_Linearized | Write_Signed
                          | Write_Protected | Write_Unprotected | Write_Stamped | Write_Comments
                        or else Allowed (App, T.Id, Export_Text))
            then
               Pending_Write.Replace := True;
               Queued := True;
               Finish;
            end if;
         when others => null;
      end case;
   end Document_Dialog;
   --  The dialogs around a write: a failed save, the document's password and printing.
   procedure Write_Dialog is
   begin
      case Dialog is
         when Save_Error => Resolve_Save;
         when Save_Password => Password_Key;
         when New_Password => New_Password_Key;
         when others => Print_Key;
      end case;
   end Write_Dialog;
begin
   if Dialog in Save_Error | Save_Password | Print_Setup | New_Password then
      Write_Dialog;
   elsif Key = K.Escape then
      Leave_Dialog;
   elsif Dialog = Bind_Keys then
      Assign_Key;
   elsif Dialog = Trust_List then
      Remove_Trusted;
   elsif Dialog = Recent_List then
      Open_Recent;
   elsif Dialog = Confirm_Action and then Intent = Recent_Files then
      Remove_Recent;
   elsif Intent in Trust_Certificate | Forget_Trust then
      Trust_Dialog;
   elsif Dialog = Confirm_Action and then Intent = Clear_Recent then
      if Key = K.Enter then
         Settings.Recent.Clear;
         Settings_Dirty := True;
         Finish;
      end if;
   elsif Dialog in Fill_Text | Fill_Choice then
      Fill_Field;
   elsif not Has_State then
      Finish;
   else
      Document_Dialog;
   end if;
end Handle_Dialog;
