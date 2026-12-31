with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Guikit.Layout;
with Guikit.Text_Preview;
separate (Viewer_Desktop.Show.Frame.Draw)
procedure Reflow_Text is
   package Docs renames Viewer_Document_Files;
   package Preview renames Guikit.Text_Preview;
   Line : constant Positive := 22;
   Row_Step : constant Positive := 26;
   Margin : constant Natural := 24;
   Cell : constant Positive := Guikit.Layout.Caret_Advance_Width (Line);
   Column : constant Natural := Natural'Min (Integer'Max (0, CW - 2 * Margin), 72 * Cell);
   X : constant Natural := Left_Edge + (CW - Column) / 2;

   --  One drawn row: its text, UTF-8, and its colour.
   type Shown_Row is record
      Text : Unbounded_String;
      Color : Render_Color := Text_Color;
   end record;

   package Shown_Rows is new Ada.Containers.Vectors (Positive, Shown_Row);

   Rows : Shown_Rows.Vector;

   use type Docs.Block_Kind;

   function UTF_8 (Value : Wide_Wide_String) return String is
     (Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Value));

   procedure Blank is
   begin
      if not Rows.Is_Empty and then Length (Rows.Last_Element.Text) > 0 then
         Rows.Append (Shown_Row'(others => <>));
      end if;
   end Blank;

   --  Text wrapped to the column, each row in Color.
   procedure Put (Value : String; Color : Render_Color) is
      function Only (Index : Positive) return String is
         pragma Unreferenced (Index);
      begin
         return Value;
      end Only;
   begin
      if Value'Length = 0 then
         return;
      end if;
      for R of Preview.Wrap (1, Only'Access, Column, Line) loop
         Rows.Append (Shown_Row'(Text => R.Text, Color => Color));
      end loop;
   end Put;

   Table_Row : Unbounded_String;
   Table_Line : Natural := 0;

   procedure End_Table_Row is
   begin
      if Table_Line > 0 then
         Put (To_String (Table_Row), Text_Color);
         Table_Row := Null_Unbounded_String;
         Table_Line := 0;
      end if;
   end End_Table_Row;

   Item : Docs.Document renames Tab.Reflow;
begin
   if not Tab.Reflow_Ready then
      Label (X, Top + Margin, Column, Text ("loading"), Muted_Text_Color);
      return;
   end if;
   for B of Item.Blocks loop
      case B.Kind is
         when Docs.Title | Docs.Heading =>
            Blank;
            Put (UTF_8 (Docs.Text_Of (Item, B)), (if B.Kind = Docs.Title then Accent_Blue_Color
                                                   else Accent_Gold_Color));
            Blank;
         when Docs.Paragraph =>
            Put (UTF_8 (Docs.Text_Of (Item, B)), Text_Color);
            Blank;
         when Docs.Table_Start =>
            Blank;
         when Docs.Table_Cell =>
            if B.Row /= Table_Line then
               End_Table_Row;
               Table_Line := B.Row;
            else
               Append (Table_Row, "   |   ");
            end if;
            Append (Table_Row, UTF_8 (Docs.Text_Of (Item, B)));
         when Docs.Table_End =>
            End_Table_Row;
            Blank;
         when Docs.Page_Break | Docs.Picture =>
            null;
      end case;
   end loop;
   End_Table_Row;
   while not Rows.Is_Empty and then Length (Rows.Last_Element.Text) = 0 loop
      Rows.Delete_Last;
   end loop;
   if Rows.Is_Empty then
      Label (X, Top + Margin, Column, Text ("no_text"), Muted_Text_Color);
      return;
   end if;
   declare
      Shown : constant Positive := Integer'Max (1, (CH - 2 * Margin) / Row_Step);
      Last_Top : constant Natural := Integer'Max (0, Natural (Rows.Length) - Shown);
   begin
      --  Scrolled past the end, the last rows stay at the bottom.
      Tab.Reflow_Top := Natural'Min (Tab.Reflow_Top, Last_Top);
      for I in 1 .. Natural'Min (Shown, Natural (Rows.Length) - Tab.Reflow_Top) loop
         declare
            R : Shown_Row renames Rows (Tab.Reflow_Top + I);
         begin
            if Length (R.Text) > 0 then
               Label (X, Top + Margin + (I - 1) * Row_Step, Column, To_String (R.Text), R.Color);
            end if;
         end;
      end loop;
   end;
end Reflow_Text;
