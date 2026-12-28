with Hostkit.Printing;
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
            Count : constant Natural := Local.Listed_Count (V.Entries, Filter);
         begin
            if Count = 0 then
               Label (X, Y, CW, Text (if V.Entries.Is_Empty then "empty_list" else "no_matching_marks"));
            end if;
            for I in First .. Count loop
               exit when Y + 32 > Height - 30;
               declare
                  M : Local.Mark renames V.Entries (Local.Listed (V.Entries, Filter, I));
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

   procedure Print_Preview is separate;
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

   procedure Print_Rows is
      function State (On : Boolean) return String is (Text (if On then "on_state" else "off_state"));
      function Copies return String is
         Image : constant String := Print_Choice.Copies'Image;
      begin
         return Image (Image'First + 1 .. Image'Last);
      end Copies;
      function Lower (Value : String) return String renames Ada.Characters.Handling.To_Lower;
      Per_Sheet : constant String := Viewer_Printing.Sheet_Count (Print_Choice)'Image;
      Rows : constant array (1 .. 10) of Unbounded_String :=
        [To_Unbounded_String (Text ("print_printer") & "  "
                              & (if Length (Print_Choice.Printer) > 0 then To_String (Print_Choice.Printer)
                                 else Text ("print_default"))),
         To_Unbounded_String (Text ("print_pages") & "  "
                              & (if Wide.Length (Field) > 0 then Display_Field (Field, CW) else Text ("print_all"))),
         To_Unbounded_String (Text ("print_copies") & "  " & Copies),
         To_Unbounded_String (Text ("print_two_sided") & "  " & State (Print_Choice.Two_Sided)),
         To_Unbounded_String (Text ("print_marks") & "  " & State (Print_Choice.Marks)),
         To_Unbounded_String (Text ("print_paper") & "  "
                              & Text (if Print_Choice.Paper = Hostkit.Printing.Printer_Paper then "paper_printer"
                                      else "paper_" & Lower (Print_Choice.Paper'Image))),
         To_Unbounded_String (Text ("print_orientation") & "  "
                              & Text (if Print_Choice.Orientation = Hostkit.Printing.Printer_Orientation
                                      then "orientation_automatic"
                                      else "orientation_" & Lower (Print_Choice.Orientation'Image))),
         To_Unbounded_String (Text ("print_scaling") & "  "
                              & Text (if Print_Choice.Actual_Size then "scaling_actual" else "scaling_fit")),
         To_Unbounded_String (Text ("print_per_sheet") & Per_Sheet),
         To_Unbounded_String (Text ("print_booklet") & "  " & State (Print_Choice.Booklet))];
      --  The preview takes the right half when there is room for it.
      Wide_Enough : constant Boolean := CW >= 700;
      Row_Width : constant Positive := (if Wide_Enough then CW / 2 - 20 else CW);
   begin
      Label (X, 92, CW, Text ("print_document"));
      for I in Rows'Range loop
         Label (X, 100 + 32 * I, Row_Width, (if I = Print_Row then "> " else "  ") & To_String (Rows (I)));
      end loop;
      Label (X, 100 + 32 * 11, Row_Width, Text ("print_hint"));
      if Wide_Enough then
         Label (X, 100 + 32 * 12, Row_Width, Text ("print_preview_hint"));
         Print_Preview;
      end if;
   end Print_Rows;

   --  The dialogs a write opens: overwriting, the document's password and a failed save.
   procedure Save_Rows is
   begin
      if Dialog = Confirm_Overwrite then
         Label (X, 92, CW, Text ("overwrite"));
         Label (X, 136, CW, To_String (Pending_Write.Target));
      elsif Dialog = Save_Password then
         Label (X, 92, CW, Text (if Pending_Write.Kind = Write_Signed then "sign_password" else "save_password"));
         Label (X, 136, CW, Mask (Entry_Text) & "|");
         Label (X, 172, CW, Text (if Pending_Write.Kind = Write_Signed then "sign_password_hint"
                                  else "save_password_hint"));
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
      when Recent_List =>
         Recent_Rows;
      when Trust_List =>
         Trust_Rows;
      when Edit_Note | Export_Path | Pick_Input =>
         Label (X, 92, CW, Text (Field_Hint));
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
      when Confirm_Overwrite | Save_Password | Save_Error =>
         Save_Rows;
      when Print_Setup =>
         Print_Rows;
      when Reading_Page | Settings_Pane | Page_Grid => raise Program_Error;
   end case;
end Draw_Dialog;
