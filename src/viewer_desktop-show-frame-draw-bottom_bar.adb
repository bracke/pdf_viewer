with Ada.Strings.Fixed;
with Guikit.Utf8;
separate (Viewer_Desktop.Show.Frame.Draw)
procedure Bottom_Bar is
   Bar : constant := 30;
   Top_Y : constant Natural := Natural'Max (0, Height - Bar);
   --  The fields go from the right edge leftwards; the status text has what is left.
   Right : Natural := Width;
   --  Room the status text keeps, whatever fields are left out for it.
   Status_Room : constant := 200;
   Percent : constant String := Integer'Image (Integer (Tab.Factor * 100.0)) & "%";
   --  A field as Files draws one on its bottom bar: the bar's colour, the hover's or the press's while the
   --  pointer is over one that can be clicked, and a divider on its left from the bar's top to its bottom.
   procedure Field (X, DX : Natural; Clickable : Boolean) is
      Hovered : constant Boolean := Clickable and then Under_Pointer (X, Top_Y, DX, Bar);
   begin
      Rect (X, Top_Y + 1, DX, Bar - 1,
            (if Hovered and then Win.Pressed then Pressed_Color elsif Hovered then Hover_Color else Bottom_Bar_Color));
      Rect (X, Top_Y + 1, 1, Bar - 1, Border_Color);
   end Field;
   --  A text field left of those placed, which a click runs Op from when Clickable; left out when the status text
   --  would have too little room.
   procedure Text_Field (S : String; Op : Command; Clickable : Boolean) is
      DX : constant Natural := Guikit.Utf8.Display_Units (S) * 9 + 20;
   begin
      if Right < DX + Status_Room then
         return;
      end if;
      Right := Right - DX;
      Field (Right, DX, Clickable);
      Label (Right + 10, Top_Y + 4, DX - 12, S,
             (if not Clickable then Muted_Text_Color elsif Enabled (Op) then Text_Color else Disabled_Text_Color));
      if Clickable then
         Count := Count + 1;
         Controls (Count) := (Right, Top_Y, DX, Bar, Op);
      end if;
   end Text_Field;
   --  Files' zoom slider: a thin track, filled up to the zoom, and a knob where the zoom sits; a press or a
   --  drag along it sets the zoom.
   procedure Zoom_Slider is
      DX : constant := 160;
      Track_X : constant Natural := Right - DX + 12;
      Track_W : constant := DX - 24;
      Mid : constant Natural := Top_Y + Bar / 2;
      Knob : constant Natural := Track_X + Viewer_Layout.Slider_Offset (Tab.Factor, Track_W);
   begin
      if Right < DX + Status_Room then
         return;
      end if;
      Right := Right - DX;
      Field (Right, DX, True);
      Rect (Track_X, Mid - 1, Track_W, 2, Border_Color);
      Rect (Track_X, Mid - 1, Knob - Track_X, 2, Selection_Color);
      Rect (Knob - 3, Mid - 7, 6, 14, Selection_Color);
      Slider_X := Right;
      Slider_Width := DX;
   end Zoom_Slider;
   --  The middle dot between the size's two numbers, in UTF-8 as every label is.
   Middle_Dot : constant String := [Character'Val (16#C2#), Character'Val (16#B7#)];
   --  The document's size, in kilobytes and in pages.
   function Size_Text return String is
      Kilobytes : constant Long_Long_Integer := (Long_Long_Integer (Info.Size) + 1023) / 1024;
      Image : constant String := Kilobytes'Image;
   begin
      return Image (Image'First + 1 .. Image'Last) & " kB  " & Middle_Dot & Info.Pages'Image & " "
        & Text (if Info.Pages = 1 then "page_unit" else "pages_unit");
   end Size_Text;
begin
   Slider_Width := 0;
   Rect (0, Top_Y, Width, Bar, Bottom_Bar_Color);
   Rect (0, Top_Y, Width, 1, Border_Color);
   if Info.Pages > 0 and then not Info.Busy then
      Zoom_Slider;
      Text_Field (Percent, Zoom_Percent, True);
      Text_Field (Size_Text, Go_To, False);
      Text_Field (Text ("page") & Tab.Page'Image & " /" & Info.Pages'Image, Go_To, True);
   end if;
   Label (12, Top_Y + 4, Natural'Max (1, Right - 24), Ada.Strings.Fixed.Trim (Status_Text, Ada.Strings.Left));
end Bottom_Bar;
