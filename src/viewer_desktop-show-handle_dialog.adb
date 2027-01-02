with Viewer_Signature_Art;
with Viewer_Accessibility;
with Viewer_Folder_Search;
with Viewer_Archival;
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
      Batch_Stamping := False;
      Batch_Protecting := False;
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
   --  Runs the batch the folder, target and kind chosen make, on the writer task.
   procedure Queue_Batch (Kind : Viewer_Batch.Action; Stamp : Pdflib.Page_Copies.Stamping := (others => <>)) is
   begin
      Pending_Write := (Kind => Batch_Job, Other => Pending_Other, Target => Batch_Target, Batch_Kind => Kind,
                        Part => Viewer_Archival.Level_Of (Settings.Archival_Level), Stamp => Stamp,
                        Shrink => Settings.Picture_Resolution, Quality => Settings.Picture_Quality, others => <>);
      Queued := True;
      Pending_Other := Null_Unbounded_String;
      Batch_Target := Null_Unbounded_String;
      Finish;
      Message := To_Unbounded_String (Text ("batch_working"));
   end Queue_Batch;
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
               Owner_Step := False;
               if Batch_Protecting then
                  Queue_Batch (Viewer_Batch.Password_Protected);
                  return;
               end if;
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
   --  While the placed picture is shown, Alt and the arrows move its box five points, Alt, Shift and the arrows
   --  make it five points wider or taller (Right and Up) or narrower or shorter (Left and Down), and Alt and Page Up
   --  or Page Down make it ten percent more or less opaque.
   function Adjust_Picture return Boolean is
      Step : constant Long_Float := 5.0;
      Low : Geometry.Point renames Place_Box.Lower_Left;
      High : Geometry.Point renames Place_Box.Upper_Right;
      procedure Resize (Width, Height : Long_Float) is
      begin
         High.X := Long_Float'Max (Low.X + Step, High.X + Width);
         High.Y := Long_Float'Max (Low.Y + Step, High.Y + Height);
      end Resize;
      procedure Shift_By (X, Y : Long_Float) is
      begin
         Low := (Low.X + X, Low.Y + Y);
         High := (High.X + X, High.Y + Y);
      end Shift_By;
   begin
      if not (Previewing_Picture and then E.Alt)
        or else Key not in K.Left | K.Right | K.Up | K.Down | K.Page_Up | K.Page_Down
      then
         return False;
      end if;
      case Key is
         when K.Page_Up => Place_Opacity := Natural'Min (100, Place_Opacity + 10);
         when K.Page_Down => Place_Opacity := Natural'Max (10, Place_Opacity - 10);
         when others =>
            declare
               X : constant Long_Float := (case Key is when K.Left => -Step, when K.Right => Step, when others => 0.0);
               Y : constant Long_Float := (case Key is when K.Down => -Step, when K.Up => Step, when others => 0.0);
            begin
               if E.Shift then
                  Resize (X, Y);
               else
                  Shift_By (X, Y);
               end if;
            end;
      end case;
      return True;
   end Adjust_Picture;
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

   --  The folder to search, then the text; then the search runs on the writer task.
   procedure Folder_Key is
   begin
      if Key /= K.Enter then
         Edit (Field, E, 4096);
      elsif Wide.Length (Field) = 0 then
         null;
      elsif Length (Pending_Other) = 0 then
         Pending_Other := To_Unbounded_String (Input_Value);
         Field := Wide.Null_Unbounded_Wide_Wide_String;
         Caret := 0;
         Origin := 0;
      else
         Pending_Write := (Kind => Folder_Search_Job, Other => Pending_Other,
                           Target => To_Unbounded_String (Input_Value), others => <>);
         Queued := True;
         Pending_Other := Null_Unbounded_String;
         Finish;
         Message := To_Unbounded_String (Text ("folder_searching"));
      end if;
   end Folder_Key;

   --  A batch's folder, then the folder for its copies; then the kind of copy is chosen from a list.
   procedure Batch_Key is
      package P renames Pdflib.Page_Copies;
      Watermark : P.Stamping;
   begin
      if Key /= K.Enter then
         Edit (Field, E, 4096);
      elsif Wide.Length (Field) = 0 then
         null;
      elsif Batch_Stamping then
         Watermark.Stamps.Append (P.Page_Stamp'(Text => Field, Place => P.Across, Size => 0.0, Gray => 0.5,
                                                  Opacity => 0.3));
         Queue_Batch (Viewer_Batch.Watermarked, Watermark);
      elsif Length (Pending_Other) = 0 then
         Pending_Other := To_Unbounded_String (Input_Value);
         Field := Wide.Null_Unbounded_Wide_Wide_String;
         Caret := 0;
         Origin := 0;
      else
         Batch_Target := To_Unbounded_String (Input_Value);
         Field := Wide.Null_Unbounded_Wide_Wide_String;
         Caret := 0;
         Origin := 0;
         Mark_Index := 1;
         Dialog := Batch_Choice;
      end if;
   end Batch_Key;

   --  The pictures for a new PDF, then its path; then its paper is chosen from a list.
   procedure Pictures_Key is
   begin
      if Key /= K.Enter then
         Edit (Field, E, 4096);
      elsif Wide.Length (Field) = 0 then
         null;
      elsif Length (Pending_Other) = 0 then
         Pending_Other := To_Unbounded_String (Input_Value);
         Field := Wide.Null_Unbounded_Wide_Wide_String;
         Caret := 0;
         Origin := 0;
      else
         Batch_Target := To_Unbounded_String (Input_Value);
         Field := Wide.Null_Unbounded_Wide_Wide_String;
         Caret := 0;
         Origin := 0;
         Mark_Index := 2;
         Dialog := Batch_Choice;
      end if;
   end Pictures_Key;

   --  Choose the kind of copy a batch makes; the batch then runs on the writer task.
   procedure Batch_Pick is
      Kinds : constant Natural := Viewer_Batch.Action'Pos (Viewer_Batch.Action'Last) + 1;
   begin
      if Intent = Pictures_To_PDF then
         --  The paper: a page of each picture's shape, A4 or Letter.
         Move (3);
         if Key = K.Enter and then Mark_Index in 1 .. 3 then
            Pending_Write := (Kind => Pictures_Job, Other => Pending_Other, Target => Batch_Target,
                              Paper => Pdflib.Picture_Documents.Paper'Val (Mark_Index - 1), others => <>);
            Queued := True;
            Pending_Other := Null_Unbounded_String;
            Batch_Target := Null_Unbounded_String;
            Finish;
            Message := To_Unbounded_String (Text ("pictures_working"));
         end if;
         return;
      end if;
      Move (Kinds);
      if Key /= K.Enter or else Mark_Index not in 1 .. Kinds then
         return;
      end if;
      case Viewer_Batch.Action'Val (Mark_Index - 1) is
         when Viewer_Batch.Password_Protected =>
            --  The passwords first, as for one protected copy.
            Batch_Protecting := True;
            Viewer_Copies.New_Key.Drop;
            Viewer_Copies.New_Owner_Key.Drop;
            Clear (Entry_Text);
            Owner_Step := False;
            Dialog := New_Password;
         when Viewer_Batch.Watermarked =>
            --  The text first.
            Batch_Stamping := True;
            Field := Wide.Null_Unbounded_Wide_Wide_String;
            Caret := 0;
            Origin := 0;
            Dialog := Pick_Input;
         when others => Queue_Batch (Viewer_Batch.Action'Val (Mark_Index - 1));
      end case;
   end Batch_Pick;

   --  Choose a folder search's hit: its file opens, or comes forward when open, at the hit's page.
   procedure Open_Hit is
   begin
      Move (Folder_Found.Last_Index);
      if Key = K.Enter and then Mark_Index in 1 .. Folder_Found.Last_Index then
         declare
            Chosen : constant Viewer_Folder_Search.Hit := Folder_Found (Mark_Index);
            Path : constant String := To_String (Chosen.Path);
         begin
            Finish;
            Add (Path);
            if Tabs (Current).Source = Chosen.Path then
               if Tabs (Current).Restored then
                  Jump (Chosen.Page);
               else
                  Tabs (Current).Wanted := Chosen.Page;
               end if;
            end if;
         end;
      end if;
   end Open_Hit;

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
         Count : constant Natural := Local.Listed_Count (V.Entries, Filter, Mark_Words'Access);
         Index : Positive;
      begin
         if Key = K.S and then not E.Primary and then not Finding then
            Marks_Order := (if Local."=" (Marks_Order, Local.Mark_Order'Last) then Local.Mark_Order'First
                            else Local.Mark_Order'Succ (Marks_Order));
            Mark_Index := 1;
            Message := To_Unbounded_String
              (Text ("marks_sorted") & " " & Text (Ada.Characters.Handling.To_Lower (Marks_Order'Image)));
            return;
         end if;
         if Find_Input then
            return;
         end if;
         Move (Count);
         if Mark_Index <= Count then
            Index := Local.Listed (V.Entries, Filter, Mark_Index, Mark_Words'Access, Marks_Order);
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
                                  Opacity => Long_Float (Place_Opacity) / 100.0, others => <>));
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
                                    when Save_Summary | Save_Summary_Pages => Write_Summary,
                                    when Save_Archival => Write_Archival,
                                    when Sign_Copy => Write_Signed, when Unprotect_Copy => Write_Unprotected,
                                    when Stamp_Footer .. Stamp_Picture => Write_Stamped,
                                    when Export_Comments => Write_Comments, when Import_Comments => Read_Comments,
                                    when Save_Attachment => Write_Attachment, when others => Write_MD),
                           Slot => T.Slot, Page => (if Intent = Save_Attachment then Mark_Index else T.Page),
                           DPI => Settings.Image_DPI,
                           Part => Viewer_Archival.Level_Of (Settings.Archival_Level),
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
                           Keep_Images => Intent = Save_Smaller_Lossless, Shrink => Settings.Picture_Resolution,
                           Quality => Settings.Picture_Quality, Stamp => Stamp_Of,
                           Names => (if Intent in Save_Summary | Save_Summary_Pages then Summary_Words
                                     else (others => <>)),
                           With_Pages => Intent = Save_Summary_Pages,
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

      --  An accessible copy's answers in turn: the language, the title, each picture's alternative text (an empty
      --  one leaves it without), then the new file. Each picture is asked for with its page shown.
      procedure Accessible_Answer is
         package C renames Pdflib.Annotation_Copies;
         Answer : constant String := Input_Value;
         Count : constant Natural := Natural (Accessible_Figures.Length);
         procedure Ask (Value : String) is
         begin
            Field := Wide.To_Unbounded_Wide_Wide_String (UTF.Decode (Value));
            Caret := Wide.Length (Field);
            Origin := 0;
         end Ask;
         procedure Next is
         begin
            Accessible_Step := Accessible_Step + 1;
            if Describing then
               Ask ("");
               if Accessible_Figures (Accessible_Step - 1).Page > 0 then
                  Jump (Accessible_Figures (Accessible_Step - 1).Page);
               end if;
            else
               Ask ("");
            end if;
         end Next;
      begin
         case Accessible_Step is
            when 0 =>
               if Answer /= "" and then not Viewer_Accessibility.Valid_Language (Answer) then
                  Message := To_Unbounded_String (Text ("accessible_language_refused"));
                  return;
               end if;
               Accessible_Fixes.Language := To_Unbounded_String (Answer);
               Accessible_Step := 1;
               Ask (To_String (Accessible_Old.Title));
            when 1 =>
               Accessible_Fixes.Title := To_Unbounded_String (Answer);
               Accessible_Fixes.Show_Title := Answer /= "" or else Length (Accessible_Old.Title) > 0;
               Next;
            when others =>
               if Describing then
                  if Answer /= "" then
                     Accessible_Fixes.Alternatives.Append
                       (C.Alternative'(Element => Accessible_Figures (Accessible_Step - 1).Element,
                                       Text => To_Unbounded_String (Answer)));
                  end if;
                  Next;
               elsif Answer = "" then
                  null;
               elsif not C.Any (Accessible_Fixes) then
                  Message := To_Unbounded_String (Text ("accessible_nothing"));
                  Finish;
               else
                  Pending_Write := (Kind => Write_Accessible, Slot => T.Slot, Source => T.Source,
                                    Target => To_Unbounded_String (Answer), Data => V, Fills => Fill_List (T),
                                    Fixes => Accessible_Fixes, others => <>);
                  Queued := True;
                  Finish;
               end if;
         end case;
         if Accessible_Step > Count + 2 then
            Finish;
         end if;
      end Accessible_Answer;
      --  The next answer for a copy with other properties: the title, the author, the subject and the keywords, each
      --  shown as it is and taken when changed, then the new PDF.
      procedure Properties_Answer is
         Answer : constant String := Input_Value;
         function Changed (Old : Unbounded_String) return Unbounded_String is
           (if Answer = To_String (Old) then Null_Unbounded_String else To_Unbounded_String (Answer));
         procedure Ask (Value : Unbounded_String) is
         begin
            Field := Wide.To_Unbounded_Wide_Wide_String (UTF.Decode (To_String (Value)));
            Caret := Wide.Length (Field);
            Origin := 0;
         end Ask;
      begin
         case Accessible_Step is
            when 0 =>
               Accessible_Fixes.Title := Changed (Accessible_Old.Title);
               Ask (Accessible_Old.Author);
            when 1 =>
               Accessible_Fixes.Author := Changed (Accessible_Old.Author);
               Ask (Accessible_Old.Subject);
            when 2 =>
               Accessible_Fixes.Subject := Changed (Accessible_Old.Subject);
               Ask (Accessible_Old.Keywords);
            when 3 =>
               Accessible_Fixes.Keywords := Changed (Accessible_Old.Keywords);
               Ask (Null_Unbounded_String);
            when others =>
               if Answer = "" then
                  return;
               elsif not Pdflib.Annotation_Copies.Any (Accessible_Fixes) then
                  Message := To_Unbounded_String (Text ("properties_nothing"));
               else
                  Pending_Write := (Kind => Write_Accessible, Slot => T.Slot, Source => T.Source,
                                    Target => To_Unbounded_String (Answer), Data => V, Fills => Fill_List (T),
                                    Fixes => Accessible_Fixes, Fix_Intent => Save_Properties, others => <>);
                  Queued := True;
               end if;
               Finish;
               return;
         end case;
         Accessible_Step := Accessible_Step + 1;
      end Properties_Answer;

      --  The label ranges typed, such as "1 i, 5 1, 20 A-1": each a page and the first page's label, whose end says
      --  how the range is numbered and from what: digits decimal, i v x l c d m Roman in their case, one other
      --  letter letters in its case, nothing the prefix only; what is before it is the prefix. False when a range
      --  is not so, or the pages do not start at 1 and rise within the document.
      function Parse_Labels (Typed : String; Into : out Pdflib.Annotation_Copies.Label_Vectors.Vector)
        return Boolean
      is
         package C renames Pdflib.Annotation_Copies;
         Count : constant Natural := Inspect (App, T.Id).Pages;
         First : Positive := Typed'First;
         function Roman_Value (Numeral : String) return Natural is
            function Digit (Ch : Character) return Integer is
              (case Ada.Characters.Handling.To_Lower (Ch) is
                  when 'i' => 1, when 'v' => 5, when 'x' => 10, when 'l' => 50, when 'c' => 100, when 'd' => 500,
                  when 'm' => 1000, when others => 0);
            Total : Integer := 0;
         begin
            --  A digit before a larger one is subtracted, as in iv.
            for I in Numeral'Range loop
               if I < Numeral'Last and then Digit (Numeral (I)) < Digit (Numeral (I + 1)) then
                  Total := Total - Digit (Numeral (I));
               else
                  Total := Total + Digit (Numeral (I));
               end if;
            end loop;
            return Natural'Max (1, Total);
         end Roman_Value;
      begin
         Into.Clear;
         while First <= Typed'Last loop
            declare
               Stop : constant Natural :=
                 (if Ada.Strings.Fixed.Index (Typed (First .. Typed'Last), ",") = 0 then Typed'Last
                  else Ada.Strings.Fixed.Index (Typed (First .. Typed'Last), ",") - 1);
               Part : constant String := Ada.Strings.Fixed.Trim (Typed (First .. Stop), Ada.Strings.Both);
               Space : constant Natural := Ada.Strings.Fixed.Index (Part, " ");
               Item : C.Label_Range;
            begin
               First := Stop + 2;
               if Space = 0 or else Space = Part'First
                 or else not (for all Ch of Part (Part'First .. Space - 1) => Ch in '0' .. '9')
                 or else Space - Part'First > 6
               then
                  return False;
               end if;
               Item.First_Page := Natural'Max (1, Natural'Value (Part (Part'First .. Space - 1)));
               declare
                  Label : constant String := Ada.Strings.Fixed.Trim (Part (Space + 1 .. Part'Last), Ada.Strings.Both);
                  Tail : Natural := Label'Last + 1;
               begin
                  if Label'Length > 0 and then Label (Label'Last) in '0' .. '9' then
                     while Tail > Label'First and then Label (Tail - 1) in '0' .. '9' loop
                        Tail := Tail - 1;
                     end loop;
                     if Label'Last - Tail > 6 then
                        return False;
                     end if;
                     Item.Style := C.Decimal;
                     Item.Start := Natural'Max (1, Natural'Value (Label (Tail .. Label'Last)));
                  elsif Label'Length > 0 and then Label (Label'Last) in 'i' | 'v' | 'x' | 'l' | 'c' | 'd' | 'm' then
                     while Tail > Label'First and then Label (Tail - 1) in 'i' | 'v' | 'x' | 'l' | 'c' | 'd' | 'm' loop
                        Tail := Tail - 1;
                     end loop;
                     Item.Style := C.Lower_Roman;
                     Item.Start := Natural'Max (1, Roman_Value (Label (Tail .. Label'Last)));
                  elsif Label'Length > 0 and then Label (Label'Last) in 'I' | 'V' | 'X' | 'L' | 'C' | 'D' | 'M' then
                     while Tail > Label'First and then Label (Tail - 1) in 'I' | 'V' | 'X' | 'L' | 'C' | 'D' | 'M' loop
                        Tail := Tail - 1;
                     end loop;
                     Item.Style := C.Upper_Roman;
                     Item.Start := Natural'Max (1, Roman_Value (Label (Tail .. Label'Last)));
                  elsif Label'Length > 0 and then Label (Label'Last) in 'a' .. 'z' then
                     Tail := Label'Last;
                     Item.Style := C.Lower_Letters;
                     Item.Start := Character'Pos (Label (Label'Last)) - Character'Pos ('a') + 1;
                  elsif Label'Length > 0 and then Label (Label'Last) in 'A' .. 'Z' then
                     Tail := Label'Last;
                     Item.Style := C.Upper_Letters;
                     Item.Start := Character'Pos (Label (Label'Last)) - Character'Pos ('A') + 1;
                  else
                     Item.Style := C.No_Numbers;
                  end if;
                  Item.Prefix := To_Unbounded_String (Label (Label'First .. Tail - 1));
               end;
               if Item.First_Page > Count
                 or else (Into.Is_Empty and then Item.First_Page /= 1)
                 or else (not Into.Is_Empty and then Item.First_Page <= Into.Last_Element.First_Page)
                 or else Natural (Into.Length) >= C.Max_Label_Ranges
               then
                  return False;
               end if;
               Into.Append (Item);
            end;
         end loop;
         return True;
      end Parse_Labels;

      --  The options of a drop-down list, separated by commas and trimmed of spaces; none when one is empty or
      --  given twice, or there are more than a list takes.
      function Parse_Options (Answer : String) return Pdflib.Annotation_Copies.Name_Vectors.Vector is
         package C renames Pdflib.Annotation_Copies;
         Options : C.Name_Vectors.Vector;
         From : Positive := Answer'First;
      begin
         for I in Answer'First .. Answer'Last + 1 loop
            if I > Answer'Last or else Answer (I) = ',' then
               declare
                  Option : constant Unbounded_String :=
                    To_Unbounded_String (Ada.Strings.Fixed.Trim (Answer (From .. I - 1), Ada.Strings.Both));
               begin
                  if Length (Option) = 0 or else Options.Contains (Option)
                    or else Natural (Options.Length) = C.Max_Field_Options
                  then
                     return C.Name_Vectors.Empty_Vector;
                  end if;
                  Options.Append (Option);
               end;
               From := I + 1;
            end if;
         end loop;
         return Options;
      end Parse_Options;

      --  A link's target typed: a page number within the document, or a web address with its scheme and no spaces.
      function Parse_Target (Answer : String; Page : out Natural; URI : out Unbounded_String) return Boolean is
         Count : constant Natural := Inspect (App, T.Id).Pages;
      begin
         Page := 0;
         URI := Null_Unbounded_String;
         if Answer'Length in 1 .. 6 and then (for all Ch of Answer => Ch in '0' .. '9')
           and then Natural'Value (Answer) in 1 .. Count
         then
            Page := Natural'Value (Answer);
            return True;
         elsif Answer'Length in 1 .. Pdflib.Annotation_Copies.Max_URI
           and then (for all Ch of Answer => Ch in '!' .. '~')
           and then Ada.Strings.Fixed.Index (Answer, ":") > 1
         then
            URI := To_Unbounded_String (Answer);
            return True;
         end if;
         return False;
      end Parse_Target;

      --  The signature picture's path: kept in the settings when a file is there, then placing starts if the
      --  picture was asked for to sign with.
      procedure Signature_Answer is
         Path : constant String := Input_Value;
      begin
         if Path'Length = 0 or else Path'Length > Viewer_Settings.Longest_Signature
           or else not Ada.Directories.Exists (Path)
           or else Ada.Directories."/=" (Ada.Directories.Kind (Path), Ada.Directories.Ordinary_File)
         then
            Message := To_Unbounded_String (Text ("stamp_picture_missing"));
            return;
         end if;
         Settings.Signature_Picture := To_Unbounded_String (Path);
         Settings_Dirty := Can_Write and then Settings.Writable;
         Finish;
         if Intent = Sign_With_Picture then
            Start_Signing;
         else
            Message := To_Unbounded_String (Text ("signature_chosen"));
         end if;
      end Signature_Answer;

      --  The name to sign with, set as an SVG signature picture that becomes the setting; placing starts.
      --  The comment filter given, shown in Annotations unless Details is open.
      procedure Filter_Answer is
         Words : constant String := Ada.Strings.Fixed.Trim (Input_Value, Ada.Strings.Both);
      begin
         T.Comment_Filter := To_Unbounded_String (Words);
         Finish;
         if Panel_Mode not in Details | Annotations then
            Set_Section (Annotations);
         end if;
         T.Row := 1;
         Message := To_Unbounded_String (if Words'Length = 0 then Text ("filter_cleared")
                                         else Text ("filter_set") & " " & Words);
      end Filter_Answer;
      procedure Typed_Answer is
         SVG : constant String := Viewer_Signature_Art.Typed (Input_Value);
      begin
         if SVG'Length = 0 then
            Message := To_Unbounded_String (Text ("signature_name_refused"));
            return;
         end if;
         declare
            Path : constant String := Keep_Signature (SVG);
         begin
            if Path'Length = 0 or else Path'Length > Viewer_Settings.Longest_Signature then
               Message := To_Unbounded_String (Text ("signature_not_kept"));
               return;
            end if;
            Settings.Signature_Picture := To_Unbounded_String (Path);
            Settings_Dirty := Can_Write and then Settings.Writable;
         end;
         Finish;
         Start_Signing;
      end Typed_Answer;

      --  The link's new target, kept with the document's other annotation changes.
      procedure Retarget_Answer is
         S : Record_State renames States (T.Slot);
         C : Local.Annotation_Change := Annotating;
      begin
         if not Parse_Target (Input_Value, C.Target_Page, C.URI) then
            Message := To_Unbounded_String (Text ("link_refused"));
            return;
         end if;
         C.Retargeted := True;
         if Local.Put_Change (S.Data, C) then
            S.Due := Time_First;
            Message := To_Unbounded_String (Text ("link_retargeted"));
         else
            Message := To_Unbounded_String (Text ("limit"));
         end if;
         Finish;
      end Retarget_Answer;

      --  The next answer for a copy with an attached file, page labels or a link, then the new PDF.
      procedure Fix_Answer is
         package C renames Pdflib.Annotation_Copies;
         Answer : constant String := Input_Value;
         procedure Next is
         begin
            Accessible_Step := Accessible_Step + 1;
            Field := Wide.Null_Unbounded_Wide_Wide_String;
            Caret := 0;
            Origin := 0;
            Message := Null_Unbounded_String;
         end Next;
         Final : constant Natural :=
           (case Intent is when Attach_File | Add_Radio_Button | Add_Drop_Down => 2, when Remove_Attachment => 0,
               when others => 1);
      begin
         if Accessible_Step = Final then
            if Answer /= "" then
               Pending_Write := (Kind => Write_Accessible, Slot => T.Slot, Source => T.Source,
                                 Target => To_Unbounded_String (Answer), Data => V, Fills => Fill_List (T),
                                 Fixes => Accessible_Fixes, Fix_Intent => Intent, Attach_Path => Pending_Other,
                                 others => <>);
               Queued := True;
               Finish;
            elsif Intent = Add_Radio_Button then
               --  No copy yet: the next button's area, two clicks on a page.
               Finish;
               Adding_Button := True;
               Linking := True;
               Area_For := For_Radio_Button;
               Crop_Points := 0;
               Field := Wide.Null_Unbounded_Wide_Wide_String;
               Message := To_Unbounded_String (Text ("radio_next_hint"));
            end if;
            return;
         end if;
         case Intent is
            when Attach_File =>
               if Accessible_Step = 0 then
                  if Answer = "" or else not Ada.Directories.Exists (Answer)
                    or else Ada.Directories."/=" (Ada.Directories.Kind (Answer), Ada.Directories.Ordinary_File)
                  then
                     Message := To_Unbounded_String (Text ("attach_unreadable"));
                     return;
                  end if;
                  Pending_Other := To_Unbounded_String (Answer);
                  Accessible_Fixes.Attachments.Append
                    (C.Attachment'(Name => To_Unbounded_String (Ada.Directories.Simple_Name (Answer)), others => <>));
               else
                  declare
                     File : C.Attachment := Accessible_Fixes.Attachments.First_Element;
                  begin
                     File.Description := To_Unbounded_String (Answer);
                     Accessible_Fixes.Attachments.Replace_Element (1, File);
                  end;
               end if;
            when Set_Page_Labels =>
               Accessible_Fixes.Set_Labels := True;
               if not Parse_Labels (Answer, Accessible_Fixes.Labels) then
                  Message := To_Unbounded_String (Text ("labels_refused"));
                  return;
               end if;
            when Add_Link =>
               declare
                  L : C.Link := Accessible_Fixes.Links.First_Element;
               begin
                  if not Parse_Target (Answer, L.Target_Page, L.URI) then
                     Message := To_Unbounded_String (Text ("link_refused"));
                     return;
                  end if;
                  Accessible_Fixes.Links.Replace_Element (1, L);
               end;
            when Add_Text_Field | Add_Check_Box | Add_Radio_Button | Add_Drop_Down | Add_Signature_Field =>
               declare
                  Last : constant Positive := Accessible_Fixes.Fields.Last_Index;
                  F : C.New_Field := Accessible_Fixes.Fields (Last);
               begin
                  if Accessible_Step = 0 then
                     --  A name of 1 .. 128 bytes without '.', which would make it a field under another.
                     if Answer = "" or else Answer'Length > C.Max_Field_Name
                       or else (for some Ch of Answer => Ch = '.')
                     then
                        Message := To_Unbounded_String (Text ("field_name_refused"));
                        return;
                     end if;
                     F.Name := To_Unbounded_String (Answer);
                     F.Tooltip := To_Unbounded_String (Answer);
                  elsif Intent = Add_Radio_Button then
                     --  The button's choice: letters, digits, '-' and '_', not Off, unlike the group's others.
                     if Answer'Length not in 1 .. C.Max_Choice_Name or else Answer = "Off"
                       or else (for some Ch of Answer => Ch not in 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | '-' | '_')
                       or else (for some I in 1 .. Last - 1 => To_String (Accessible_Fixes.Fields (I).Choice) = Answer)
                     then
                        Message := To_Unbounded_String (Text ("radio_choice_refused"));
                        return;
                     end if;
                     F.Choice := To_Unbounded_String (Answer);
                  else
                     --  The list's options, separated by commas.
                     F.Options := Parse_Options (Answer);
                     if F.Options.Is_Empty then
                        Message := To_Unbounded_String (Text ("options_refused"));
                        return;
                     end if;
                  end if;
                  Accessible_Fixes.Fields.Replace_Element (Last, F);
               end;
            when others => null;
         end case;
         Next;
      end Fix_Answer;
      procedure Accept_Other is
      begin
         if Key = K.Enter and then (Wide.Length (Field) > 0 or else Editing > 0) then
            if Dialog = Edit_Note and then Can_Edit then
               declare
                  M : Local.Mark := (if Editing > 0 then V.Entries (Editing)
                                     elsif Intent = Reply_Comment then Replying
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
      end Accept_Other;
      procedure Accept_Field is
      begin
         if Key = K.Enter and then Dialog = Export_Path
           and then Intent in Attach_File | Set_Page_Labels | Add_Link | Add_Text_Field | Add_Check_Box
                             | Add_Radio_Button | Add_Drop_Down | Add_Signature_Field
                             | Remove_Attachment
         then
            Fix_Answer;
         elsif Key = K.Enter and then Dialog = Export_Path and then Intent in Sign_With_Picture | Choose_Signature then
            Signature_Answer;
         elsif Key = K.Enter and then Dialog = Export_Path and then Intent = Type_Signature then
            Typed_Answer;
         elsif Key = K.Enter and then Dialog = Export_Path and then Intent = Filter_Comments then
            Filter_Answer;
         elsif Key = K.Enter and then Dialog = Export_Path and then Intent = Retarget_Link then
            Retarget_Answer;
         elsif Key = K.Enter and then Dialog = Export_Path and then Intent = Save_Properties then
            Properties_Answer;
         elsif Key = K.Enter and then Dialog = Export_Path and then Intent = Save_Accessible then
            Accessible_Answer;
         else
            Accept_Other;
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
              and then (Pending_Write.Kind in Write_Copy | Write_Pages | Write_Redacted | Write_Smaller | Write_Summary
                          | Write_Flattened | Write_Linearized | Write_Archival | Write_Signed
                          | Write_Protected | Write_Unprotected | Write_Stamped | Write_Comments | Write_Accessible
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
   if Adjust_Picture then
      null;
   elsif Dialog in Save_Error | Save_Password | Print_Setup | New_Password then
      Write_Dialog;
   elsif Key = K.Escape then
      Leave_Dialog;
   elsif Dialog = Bind_Keys then
      Assign_Key;
   elsif Dialog = Trust_List then
      Remove_Trusted;
   elsif Dialog = Batch_Choice then
      Batch_Pick;
   elsif Dialog = Pick_Input and then Intent = Pictures_To_PDF then
      Pictures_Key;
   elsif Dialog = Pick_Input and then Intent = Batch_Copies then
      Batch_Key;
   elsif Dialog = Folder_Hits then
      Open_Hit;
   elsif Dialog = Pick_Input and then Intent = Search_Folder then
      Folder_Key;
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
