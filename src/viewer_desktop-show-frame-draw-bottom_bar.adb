with Ada.Strings.Fixed;
with Guikit.Segmented;
with Guikit.Utf8;
separate (Viewer_Desktop.Show.Frame.Draw)
--  The bottom bar as Files draws its own: at its left the layout switcher, as Files' view switcher, then the status
--  text, the page and the document's size, the zoom slider, the zoom and, at the right end, the information pane's
--  toggle.
procedure Bottom_Bar is
   --  One text line and Files' padding above and below it.
   Bar : constant := 30;
   Top_Y : constant Natural := Natural'Max (0, Height - Bar);
   --  The line text sits on, under the bar's top line and its padding.
   Text_Y : constant Natural := Top_Y + 5;
   --  The room before and after a field's text.
   Pad : constant := 8;
   --  The fields go from the right edge leftwards and the status text has what is left between them and Left.
   Left : Natural := 0;
   Right : Natural := Width;
   --  Room the status text keeps, whatever fields are left out for it.
   Status_Room : constant := 200;
   Percent : constant String := Integer'Image (Integer (Tab.Factor * 100.0)) & "%";
   --  Whether a field of DX pixels still fits, leaving the status text its room.
   function Fits (DX : Natural) return Boolean is (Right >= Left + DX + Status_Room);
   --  A field as Files draws one on its bottom bar: the bar's colour, the hover's or the press's while the
   --  pointer is over one that can be clicked, and a divider on its left from the bar's top to its bottom.
   --  A field that is On, as the information pane's toggle while the pane is open, has the selection's colour.
   procedure Field (X, DX : Natural; Clickable : Boolean; On : Boolean := False) is
      Hovered : constant Boolean := Clickable and then Under_Pointer (X, Top_Y, DX, Bar);
   begin
      Rect (X, Top_Y + 1, DX, Bar - 1,
            (if On then Selection_Color elsif Hovered and then Win.Pressed then Pressed_Color
             elsif Hovered then Hover_Color else Bottom_Bar_Color));
      Rect (X, Top_Y, 1, Bar, Border_Color);
   end Field;
   --  A text field left of those placed, which a click runs Op from when Clickable; left out when the status text
   --  would have too little room. A field that can be clicked has the text's colour, the others the muted one. It is
   --  at least as wide as Widest would need, so that what follows it stays put while its text changes.
   procedure Text_Field (S : String; Op : Command; Clickable : Boolean; Widest : String := ""; On : Boolean := False)
   is
      DX : constant Natural :=
        Natural'Max (Guikit.Utf8.Display_Units (S), Guikit.Utf8.Display_Units (Widest)) * 9 + 2 * Pad;
   begin
      if not Fits (DX) then
         return;
      end if;
      Right := Right - DX;
      Field (Right, DX, Clickable, On);
      Label (Right + Pad, Text_Y, DX - Pad, S,
             (if not Clickable then Muted_Text_Color elsif Enabled (Op) then Text_Color else Disabled_Text_Color));
      if Clickable then
         Count := Count + 1;
         Controls (Count) := (Right, Top_Y, DX, Bar, Op);
      end if;
   end Text_Field;
   --  Files' zoom slider: marks parting a thin track in equal steps, the track filled up to the zoom, and a knob
   --  where the zoom sits; a press or a drag along it sets the zoom.
   procedure Zoom_Slider is
   begin
      if not Fits (Slider_Span) then
         return;
      end if;
      Right := Right - Slider_Span;
      declare
         Track_X : constant Natural := Right + Slider_Pad;
         Track_W : constant := Slider_Span - 2 * Slider_Pad;
         Mid : constant Natural := Top_Y + 1 + (Bar - 1) / 2;
         Knob : constant Natural := Track_X + Viewer_Layout.Slider_Offset (Tab.Factor, Track_W);
         Parts : constant := 5;
      begin
         Field (Right, Slider_Span, True);
         for Part in 0 .. Parts loop
            Rect (Track_X + Track_W * Part / Parts, Mid - 4, 1, 8, Muted_Text_Color);
         end loop;
         Rect (Track_X, Mid - 1, Track_W, 2, Border_Color);
         if Knob > Track_X then
            Rect (Track_X, Mid - 1, Knob - Track_X, 2, Selection_Color);
         end if;
         Rect (Knob - 3, Mid - 7, 6, 14, Selection_Color);
      end;
      Slider_X := Right;
      Slider_Width := Slider_Span;
   end Zoom_Slider;
   --  guikit's segmented control, as Files' view switcher: a cell per layout with its picture, the shown one
   --  chosen, and a divider after it.
   procedure Layout_Switcher is
      Segments : constant Guikit.Segmented.Segment_Vectors.Vector := Layout_Segments (Text, Enabled (Switch_Mode));
      Tips : Guikit.Draw.Tooltip_Command_Vectors.Vector;
      Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector;
      Pointer_X : constant Integer := Integer (Long_Float (Win.X) * Scale);
      Line : constant := 22;
   begin
      Layout_Width := Guikit.Segmented.Natural_Width (Segments, Line);
      if Width < Layout_Width + Status_Room then
         Layout_Width := 0;
         return;
      end if;
      Guikit.Segmented.Build_Frame
        (Segments => Segments, Active => Mode'Pos (Tab.Layout) + 1, Region_X => Layout_X, Region_Y => Top_Y + 1,
         Region_Width => Layout_Width, Region_Height => Bar - 1, Clip_Width => Width, Clip_Height => Height,
         Line_Height => Line,
         Hover_X => (if not Win.Inside then -1 elsif RTL then Width - Pointer_X - 1 else Pointer_X),
         Hover_Y => (if Win.Inside then Integer (Long_Float (Win.Y) * Scale) else -1),
         Rectangles => Background, Text => Labels, Tooltips => Tips, Accessibility => Nodes);
      for M in Mode loop
         declare
            Cell_X, Cell_W : Natural;
         begin
            Guikit.Segmented.Cell_Bounds (Segments, Layout_X, Layout_Width, Line, Mode'Pos (M) + 1, Cell_X, Cell_W);
            declare
               Size : constant Natural := Natural'Min (20, Cell_W);
            begin
               Viewer_Icons.Draw (Shapes, Viewer_Icons.Shape (Layout_Icon (M)), Cell_X + (Cell_W - Size) / 2,
                                  Top_Y + 1 + (Bar - 1 - Size) / 2, Size,
                                  (if Enabled (Switch_Mode) then Text_Color else Disabled_Text_Color));
            end;
         end;
      end loop;
      Rect (Layout_X + Layout_Width, Top_Y, 1, Bar, Border_Color);
      Left := Layout_X + Layout_Width + 1;
   end Layout_Switcher;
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
   Layout_X := 0;
   Layout_Width := 0;
   Rect (0, Top_Y, Width, Bar, Bottom_Bar_Color);
   Rect (0, Top_Y, Width, 1, Border_Color);
   if Info.Pages > 0 and then not Info.Busy then
      Layout_Switcher;
      --  At the right end, as in Files, the toggle that shows and hides the information pane.
      Text_Field (Text ("info_short"), Show_Info, True, On => Information);
      Text_Field (Percent, Zoom_Percent, True, Widest => " 800%");
      Zoom_Slider;
      Text_Field (Size_Text, Go_To, False);
      Text_Field (Text ("page") & Tab.Page'Image & " /" & Info.Pages'Image, Go_To, True);
   end if;
   Label (Left + Pad + 4, Text_Y, Natural'Max (1, Right - Left - 2 * Pad - 4),
          Ada.Strings.Fixed.Trim (Status_Text, Ada.Strings.Left));
end Bottom_Bar;
