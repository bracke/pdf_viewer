with Ada.Characters.Handling;
with Ada.Strings.Fixed;
with Guikit.Layout;
with Guikit.Widgets;
with Hostkit.Printing;
with Viewer_Archival;
with Viewer_Batch;
separate (Viewer_Desktop.Show.Frame.Draw)
procedure Draw_Dialog is
   X : constant Natural := Side + 20;
   Y : Natural := 154;
   First : constant Positive := Integer'Max (1, Mark_Index - 4);
   procedure Row (I : Positive; S : String) is
   begin
      if I = Mark_Index then
         Rect (X - 4, Y - 2, CW, 26, Selected_Item_Color);
      end if;
      Label (X, Y, CW, S);
      Y := Y + 28;
   end Row;
   procedure Key_List is
   begin
      Label (X, 92, CW, Text ("shortcuts"));
      Label (X, 122, CW, Text ("shortcut_hint"));
      for I in First .. Edit_Keys'Last loop
         exit when Y + 32 > Height - 30;
         Row (I, (if I > 9 then "Alt+" & Character'Val (55 + I)
                  else (if Hostkit.Host.Current = Hostkit.Host.MacOS then "Cmd+" else "Ctrl+")
                    & Character'Val (48 + I)) & "  "
              & Text (Ada.Characters.Handling.To_Lower (Edit_Keys (I)'Image)));
      end loop;
   end Key_List;

   procedure Mark_Rows is
      Filter : constant String := UTF.Encode (Wide.To_Wide_Wide_String (Field));
   begin
      Label (X, 92, CW, Text ("browse_marks"));
      Label (X, 122, CW, (if Finding then Text ("find_marks") & "  " & Display_Field (Field, CW - 160)
                          elsif Wide.Length (Field) > 0 then Text ("find_marks") & "  " & Filter
                          else Text ("edit_hint")));
      if Has_State then
         declare
            V : Local.Snapshot renames States (Tab.Slot).Data;
            Count : constant Natural := Local.Listed_Count (V.Entries, Filter, Mark_Words'Access);
         begin
            if Count = 0 then
               Label (X, Y, CW, Text (if V.Entries.Is_Empty then "empty_list" else "no_matching_marks"));
            end if;
            for I in First .. Count loop
               exit when Y + 32 > Height - 30;
               declare
                  M : Local.Mark renames
                    V.Entries (Local.Listed (V.Entries, Filter, I, Mark_Words'Access, Marks_Order));
               begin
                  Row (I, Text (Ada.Characters.Handling.To_Lower (M.Kind'Image)) & "  " & Color_Name (M.Color)
                       & "  " & Text ("page") & M.Page'Image & "  " & To_String (M.Body_Text)
                       & "  " & To_String (M.Quote));
               end;
            end loop;
         end;
      end if;
   end Mark_Rows;

   procedure Fill_Rows is
   begin
      Label (X, 92, CW, Text (if Dialog = Fill_Text then "fill_text" else "fill_choice") & "  "
             & To_String (Filling.Field_Name));
      if Dialog = Fill_Text then
         Label (X, 136, CW, Display_Field (Field, CW));
         return;
      end if;
      Label (X, 122, CW, Text ("fill_choice_hint"));
      for I in First .. Choice_Count (Filling) loop
         exit when Y + 32 > Height - 30;
         Row (I, Choice (Filling, I, Export => False));
      end loop;
   end Fill_Rows;

   procedure Trust_Rows is
   begin
      Label (X, 92, CW, Text ("trusted_list"));
      Label (X, 122, CW, Text (if Anchors.Is_Empty then "trust_none" else "trust_list_hint"));
      for I in First .. Anchors.Last_Index loop
         exit when Y + 32 > Height - 30;
         declare
            S : constant Viewer_Trust.Summary := Viewer_Trust.Describe (Anchors (I));
         begin
            Row (I, (if Length (S.Subject) > 0 then To_String (S.Subject) else Text ("trust_unnamed"))
                 & (if Length (S.Issuer) > 0 and then S.Issuer /= S.Subject
                    then "  " & Text ("trust_issuer") & " " & To_String (S.Issuer) else "")
                 & (if S.Expires (1) /= ' ' then "  " & Text ("trust_until") & " " & S.Expires else "")
                 & "  " & S.Fingerprint);
         end;
      end loop;
   end Trust_Rows;

   --  A folder search's hits: each the file's name, its page and the text found there.
   procedure Hit_Rows is
   begin
      Label (X, 92, CW, Text ("folder_search_results"));
      Label (X, 122, CW, Text ("folder_search_results_hint"));
      for I in First .. Folder_Found.Last_Index loop
         exit when Y + 32 > Height - 30;
         Row (I, Ada.Directories.Simple_Name (To_String (Folder_Found (I).Path)) & "  " & Text ("page")
              & Natural'Image (Folder_Found (I).Page) & ": " & To_String (Folder_Found (I).Found));
      end loop;
   end Hit_Rows;

   --  The kinds of copy a batch can make, the PDF/A one named with the level the settings choose.
   procedure Batch_Rows is
   begin
      if Intent = Pictures_To_PDF then
         Label (X, 92, CW, Text ("pictures_paper"));
         Label (X, 122, CW, Text ("batch_choose_hint"));
         for Size in Pdflib.Picture_Documents.Paper loop
            Row (Pdflib.Picture_Documents.Paper'Pos (Size) + 1,
                 Text ("pictures_" & Ada.Characters.Handling.To_Lower (Size'Image)));
         end loop;
         return;
      end if;
      Label (X, 92, CW, Text ("batch_choose"));
      Label (X, 122, CW, Text ("batch_choose_hint"));
      for Kind in Viewer_Batch.Action loop
         Row (Viewer_Batch.Action'Pos (Kind) + 1,
              Text ("batch_" & Ada.Characters.Handling.To_Lower (Kind'Image))
              & (if Viewer_Batch."=" (Kind, Viewer_Batch.PDF_A) then " (" & Viewer_Archival.Name_Of
                   (Viewer_Archival.Level_Of (Settings.Archival_Level)) & ")" else ""));
      end loop;
   end Batch_Rows;

   procedure Recent_Rows is
   begin
      Label (X, 92, CW, Text ("recent_files"));
      Label (X, 122, CW, Text ("recent_hint"));
      for I in First .. Settings.Recent.Last_Index loop
         exit when Y + 32 > Height - 30;
         Row (I, Settings.Recent (I));
      end loop;
   end Recent_Rows;

   --  The print dialog: one row a choice, the one the keys change marked.
   use type Hostkit.Printing.Paper_Size;
   use type Hostkit.Printing.Paper_Orientation;

   procedure Print_Preview (Room : Box) is separate;
   --  How many of the tab's marks and annotation changes are on pages a page rewrite leaves out.
   function Marks_Lost return Natural is
      T : View renames Tabs (Current);
      Count : constant Natural := Inspect (App, T.Id).Pages;
      Kept : constant Pdflib.Page_Copies.Choice_Vectors.Vector := Viewer_Page_Copies.Kept (T.Order, Count, T.Left_Out,
                                                                                                  T.Blanks);
      function Left_Out (Page : Positive) return Boolean is (for all C of Kept => C.Blank or else C.Page /= Page);
      Lost : Natural := 0;
   begin
      if not Has_State then
         return 0;
      end if;
      for M of States (T.Slot).Data.Entries loop
         Lost := Lost + (if Left_Out (M.Page) then 1 else 0);
      end loop;
      for C of States (T.Slot).Data.Changes loop
         Lost := Lost + (if Left_Out (C.Page) then 1 else 0);
      end loop;
      return Lost;
   end Marks_Lost;
   --  What confirming the action does: a page rewrite warns that a signed document's signatures go.
   function Confirm_Hint return String is
     (case Intent is
         when Forget_Trust => "forget_trust_hint",
         when Save_In_Place => "save_in_place_hint",
         when Save_Pages_In_Place =>
           (if Tabs (Current).Signatures.Is_Empty then "save_pages_in_place_hint"
            else "save_pages_in_place_signed_hint"),
         when others => "delete_hint");

   --  The print dialog, as Files draws its own: a titled panel with its accent band and close button, the
   --  document's name, a row per setting with guikit's stepper (the page list a field), the current row ringed, a
   --  line for the preview's keys, and Print and Cancel; the sheet preview at its right.
   procedure Print_Rows is
      P : constant Print_Places := Print_Places_Now;
      Line : constant := Print_Line;
      function State (On : Boolean) return String is (Text (if On then "on_state" else "off_state"));
      function Lower (Value : String) return String renames Ada.Characters.Handling.To_Lower;
      function Trimmed (N : Integer) return String is
        (Ada.Strings.Fixed.Trim (N'Image, Ada.Strings.Left));
      function Printer_Text return String is
        (if Length (Print_Choice.Printer) > 0 then To_String (Print_Choice.Printer) else Text ("print_default"));
      function Paper_Text return String is
        (Text (if Print_Choice.Paper = Hostkit.Printing.Printer_Paper then "paper_printer"
               else "paper_" & Lower (Print_Choice.Paper'Image)));
      function Orientation_Text return String is
        (Text (if Print_Choice.Orientation = Hostkit.Printing.Printer_Orientation then "orientation_automatic"
               else "orientation_" & Lower (Print_Choice.Orientation'Image)));
      function Scaling_Text return String is
        (Text (if Print_Choice.Actual_Size then "scaling_actual" else "scaling_fit"));
      function Value_Of (I : Positive) return String is
        (case I is
            when 1 => Printer_Text,
            when 3 => Trimmed (Print_Choice.Copies),
            when 4 => State (Print_Choice.Two_Sided),
            when 5 => State (Print_Choice.Marks),
            when 6 => Paper_Text,
            when 7 => Orientation_Text,
            when 8 => Scaling_Text,
            when 9 => Trimmed (Viewer_Printing.Sheet_Count (Print_Choice)),
            when 10 => State (Print_Choice.Booklet),
            when others => UTF.Encode (Wide.To_Wide_Wide_String (Field)));
      function Over (B : Box) return Boolean is (B.Width > 0 and then Under_Pointer (B.X, B.Y, B.Width, B.Height));
      procedure Node (Role : Accessibility_Role; B : Box; Name : String; Description : String := "";
                      Selected, Focused : Boolean := False; Enabled : Boolean := True) is
      begin
         if B.Width > 0 and then B.Height > 0 then
            Pane_Nodes.Append (Accessibility_Node'(Role => Role, X => B.X, Y => B.Y, Width => B.Width,
                                                   Height => B.Height, Name => To_Unbounded_String (Clean (Name)),
                                                   Description => To_Unbounded_String (Clean (Description)),
                                                   Selected => Selected, Focused => Focused, Enabled => Enabled));
         end if;
      end Node;
      procedure Button (B : Box; Label : String) is
      begin
         if B.Width > 0 and then B.Height > 0 then
            Guikit.Widgets.Draw_Button (Background, Labels, Width, Height, B.X, B.Y, B.Width, B.Height,
                                        To_Unbounded_String (Label), Line, Hovered => Over (B),
                                        Pressed => Win.Pressed and then Over (B));
            Node (Role_Button, B, Label);
         end if;
      end Button;
      --  A setting's row: its label, then its value in a stepper, or the page list in a field.
      procedure Setting (I : Positive) is
         R : Print_Row_Places renames P.Rows (I);
         Name : constant String := Bare (Text (Print_Keys (I).all));
         Text_Y : constant Natural := R.Value.Y + (R.Value.Height - Natural'Min (Line, R.Value.Height)) / 2;
         Here : constant Boolean := I = Print_Row;
         S : constant Wide_Wide_String := Wide.To_Wide_Wide_String (Field);
         function Bytes (N : Natural) return Natural is
           (String'(UTF.Encode (S (S'First .. S'First + Natural'Min (N, S'Length) - 1)))'Length);
      begin
         if R.Value.Height = 0 or else R.Value.Width = 0 then
            return;
         end if;
         Label (R.Label.X, Text_Y, R.Label.Width, Name);
         if I = 2 then
            Guikit.Widgets.Draw_Search_Field
              (Background, Labels, Width, Height, R.Value.X, R.Value.Y, R.Value.Width, R.Value.Height,
               Text_X => R.Value.X + 8, Text_Width => Integer'Max (0, R.Value.Width - 16), Count_Width => 0,
               Content => UTF.Encode (S), Cursor => Bytes (Caret), Placeholder => Text ("print_all"), Count => "",
               Line_Height => Line, Focused => Here, Hovered => Over (R.Value),
               Selected_From => Bytes (Natural'Min (Caret, Origin)),
               Selected_To => Bytes (Natural'Max (Caret, Origin)));
            Node (Role_Text_Input, R.Value, Name, Value_Of (I), Focused => Here);
            return;
         end if;
         Guikit.Widgets.Draw_Number_Stepper
           (Background, Labels, Width, Height, Box_Y => R.Value.Y, Box_Height => R.Value.Height, Text_Y => Text_Y,
            Text_Height => Line, Value_X => R.Value.X, Value_Width => R.Value.Width,
            Value_Text => Guikit.Widgets.Fitted_Text
              (To_Unbounded_String (Value_Of (I)),
               Natural'Max (1, (R.Value.Width - Natural'Min (R.Value.Width, 16))
                               / Guikit.Layout.Caret_Advance_Width (Line))),
            Down_X => R.Back.X, Up_X => R.Forward.X, Button_Width => R.Back.Width,
            Decrement_Label => To_Unbounded_String (if I = 3 then "-" else "<"),
            Increment_Label => To_Unbounded_String (if I = 3 then "+" else ">"));
         if Here then
            Guikit.Widgets.Draw_Focus_Ring (Background, Width, Height, R.Value.X, R.Value.Y, R.Value.Width,
                                            R.Value.Height);
         end if;
         Node (Role_Static_Text, R.Value, Name, Value_Of (I), Selected => Here, Focused => Here);
         Node (Role_Button, R.Back, Name & " " & (if I = 3 then "-" else "<"));
         Node (Role_Button, R.Forward, Name & " " & (if I = 3 then "+" else ">"));
      end Setting;
   begin
      Pane_Nodes.Clear;
      Pane_X := P.Panel.X;
      Pane_Y := P.Panel.Y;
      Pane_Width := P.Panel.Width;
      Pane_Height := P.Panel.Height;
      Guikit.Widgets.Draw_Drop_Shadow (Background, Width, Height, P.Panel.X, P.Panel.Y, P.Panel.Width,
                                       P.Panel.Height, Line);
      Guikit.Widgets.Draw_Menu_Panel (Background, Width, Height, P.Panel.X, P.Panel.Y, P.Panel.Width, P.Panel.Height);
      Rect (P.Panel.X, P.Panel.Y, P.Panel.Width, Natural'Min (Guikit.Layout.Scaled (3, Line), P.Panel.Height),
            Selection_Color);
      Label (P.Title.X, P.Title.Y, P.Title.Width, Text ("print_document"));
      Node (Role_Dialog, P.Panel, Text ("print_document"), To_String (Tab.Name));
      if P.Close.Visible then
         Guikit.Widgets.Draw_Close_Button
           (Background, Labels, Width, Height, P.Close.X, P.Close.Y, P.Close.Width, P.Close.Height, Line,
            Under_Pointer (P.Close.X, P.Close.Y, P.Close.Width, P.Close.Height),
            Win.Pressed and then Under_Pointer (P.Close.X, P.Close.Y, P.Close.Width, P.Close.Height));
         Node (Role_Button, (P.Close.X, P.Close.Y, P.Close.Width, P.Close.Height), Text ("cancel"));
      end if;
      if P.Name.Height > 0 then
         Label (P.Name.X, P.Name.Y, P.Name.Width, To_String (Tab.Name));
      end if;
      for I in Print_Keys'Range loop
         Setting (I);
      end loop;
      if P.Status.Height > 0 and then P.Preview.Width > 0 then
         Label (P.Status.X, P.Status.Y, P.Status.Width, Text ("print_preview_hint"), Muted_Text_Color);
         Node (Role_Static_Text, P.Status, Text ("print_preview_hint"));
      end if;
      Button (P.Print, Text ("print_document"));
      Button (P.Cancel, Text ("cancel"));
      if P.Preview.Width > 0 then
         Print_Preview (P.Preview);
      end if;
   end Print_Rows;

   --  The dialogs a write opens: overwriting, the document's password and a failed save.
   procedure Save_Rows is
   begin
      if Dialog = Confirm_Overwrite then
         Label (X, 92, CW, Text ("overwrite"));
         Label (X, 136, CW, To_String (Pending_Write.Target));
      elsif Dialog = New_Password then
         Label (X, 92, CW, Text (if Owner_Step then "new_owner_password" else "new_password"));
         Label (X, 136, CW, Mask (Entry_Text) & "|");
         Label (X, 172, CW, Text (if Owner_Step then "new_owner_password_hint" else "new_password_hint"));
      elsif Dialog = Save_Password then
         Label (X, 92, CW, Text (if Pending_Write.Kind = Write_Signed and then not Asks_Document_Password
                                 then "sign_password" else "save_password"));
         Label (X, 136, CW, Mask (Entry_Text) & "|");
         Label (X, 172, CW, Text (if Pending_Write.Kind = Write_Signed and then not Asks_Document_Password
                                  then "sign_password_hint" else "save_password_hint"));
      else
         Label (X, 92, CW, Text ("save_failed"), Error_Text_Color);
         Label (X, 136, CW, Text ("save_hint"));
      end if;
   end Save_Rows;

begin
   case Dialog is
      when Bind_Keys =>
         Key_List;
      when Mark_List =>
         Mark_Rows;
      when Batch_Choice =>
         Batch_Rows;
      when Folder_Hits =>
         Hit_Rows;
      when Recent_List =>
         Recent_Rows;
      when Trust_List =>
         Trust_Rows;
      when Edit_Note | Export_Path | Pick_Input =>
         Label (X, 92, CW, Text (Field_Hint) & Field_Note);
         Label (X, 136, CW, Display_Field (Field, CW));
      when Confirm_Action =>
         Label (X, 92, CW, Text (Ada.Characters.Handling.To_Lower (Intent'Image)));
         Label (X, 136, CW, Text (Confirm_Hint));
         if Intent = Save_Pages_In_Place and then Marks_Lost > 0 then
            Label (X, 172, CW, Text ("marks_left_out") & Natural'Image (Marks_Lost));
         end if;
         if Intent = Recent_Files then
            Label (X, 172, CW, To_String (Pending_Recent));
         end if;
      when Fill_Text | Fill_Choice =>
         Fill_Rows;
      when Confirm_Overwrite | Save_Password | Save_Error | New_Password =>
         Save_Rows;
      when Print_Setup =>
         Print_Rows;
      when Reading_Page | Settings_Pane | Page_Grid => raise Program_Error;
   end case;
end Draw_Dialog;
