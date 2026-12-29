with Guikit.Segmented;
separate (Viewer_Desktop.Show.Frame.Draw)
--  The tooltip of what rests under the pointer, after half a second: a toolbar button's command, as Files shows
--  its own; on the tab bar, a tab's whole path, its close button's command or the New Tab button's; on the bottom
--  bar, a layout's name, the zoom slider's or a field's command, over the bar.
procedure Tooltip is
   --  Name in a tooltip under the place that starts at X and ends at Bottom, or over it when Above.
   procedure Tip (Name : String; X, Bottom : Natural; Above : Boolean := False) is
      Tip_W : constant Positive := Natural'Min (Width, Guikit.Utf8.Display_Units (Name) * 9 + 16);
      Tip_X : constant Natural := Natural'Min (X, Width - Tip_W);
      Tip_Y : constant Natural := (if Above then Natural'Max (0, Bottom - 32) else Bottom + 4);
   begin
      Guikit.Widgets.Draw_Tooltip
        (Background, Labels, Width, Height, Tip_X, Tip_Y, Tip_W, 28, Tip_X + 8, Tip_Y + 3, Tip_W - 16, 22,
         To_Unbounded_String (Clean (Name)), False);
   end Tip;

   Bar_Top : constant Natural := Natural'Max (0, Height - 30);
   --  The bottom bar's tooltip over its layout switcher or its zoom slider, if the pointer rests on one.
   function Bar_Tip return Boolean is
      Pointer_X : constant Integer := Integer (Long_Float (Win.X) * Scale);
      Cell : constant Natural :=
        (if Layout_Width > 0 and then Under_Pointer (Layout_X, Bar_Top, Layout_Width, 30)
         then Guikit.Segmented.Cell_At (Layout_Segments (Text), Layout_X, Layout_Width, 22,
                                        (if RTL then Width - Pointer_X - 1 else Pointer_X))
         else 0);
   begin
      if Cell > 0 then
         Tip (Text (Layout_Key (Mode'Val (Cell - 1))), Layout_X, Bar_Top, Above => True);
         return True;
      elsif Slider_Width > 0 and then Under_Pointer (Slider_X, Bar_Top, Slider_Width, 30) then
         Tip (Caption (Zoom_Percent), Slider_X, Bar_Top, Above => True);
         return True;
      end if;
      return False;
   end Bar_Tip;

   --  The tab bar's tooltip, if the pointer rests on it.
   function Tab_Tip return Boolean is
      Offset : Natural := 0;
   begin
      for I in First_Tab .. Tabs.all'Last loop
         exit when Offset + Tab_Span > Width;
         if Tabs (I).Id /= 0 then
            if Under_Pointer (Close_Of (Offset).X, 0, Close_Of (Offset).Size, Tab_Bar_Height) then
               Tip (Caption (Close_Tab), Offset, Tab_Bar_Height);
               return True;
            elsif Under_Pointer (Offset, 0, Tab_Span, Tab_Bar_Height) then
               Tip (To_String (Tabs (I).Source), Offset, Tab_Bar_Height);
               return True;
            end if;
            Offset := Offset + Tab_Span;
         end if;
      end loop;
      if Under_Pointer (Offset, 0, Tab_Bar_Height, Tab_Bar_Height) then
         Tip (Caption (Choose), Offset, Tab_Bar_Height);
         return True;
      end if;
      return False;
   end Tab_Tip;
begin
   --  Nothing under the settings pane's backdrop has one, as in Files.
   if not Win.Inside or else Win.Pressed or else Clock - Win.Rest < Tip_Delay or else Focused
     or else Dialog = Settings_Pane or else Tab_Tip
     or else Bar_Tip
   then
      return;
   end if;
   for I in 1 .. Count loop
      declare
         B : Button renames Controls (I);
      begin
         if B.Y in Toolbar_Top .. Toolbar_Top + 39 and then Under_Pointer (B.X, B.Y, B.Width, B.Height) then
            Tip (Caption (B.Op), B.X, Toolbar_Top + 40);
            return;
         elsif B.Y = Bar_Top and then Under_Pointer (B.X, B.Y, B.Width, B.Height) then
            Tip (Caption (B.Op), B.X, Bar_Top, Above => True);
            return;
         elsif Under_Pointer (B.X, B.Y, B.Width, B.Height) then
            --  Elsewhere, such as the sidebar's close button: under it.
            Tip (Caption (B.Op), B.X, B.Y + B.Height);
            return;
         end if;
      end;
   end loop;
end Tooltip;
