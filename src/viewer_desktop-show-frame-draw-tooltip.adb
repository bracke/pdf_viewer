separate (Viewer_Desktop.Show.Frame.Draw)
--  The tooltip of what rests under the pointer, after half a second: a toolbar button's command, as Files shows
--  its own; on the tab bar, a tab's whole path, its close button's command or the New Tab button's.
procedure Tooltip is
   --  Name in a tooltip under the place that starts at X and ends at Bottom.
   procedure Tip (Name : String; X, Bottom : Natural) is
      Tip_W : constant Positive := Natural'Min (Width, Guikit.Utf8.Display_Units (Name) * 9 + 16);
      Tip_X : constant Natural := Natural'Min (X, Width - Tip_W);
   begin
      Guikit.Widgets.Draw_Tooltip
        (Background, Labels, Width, Height, Tip_X, Bottom + 4, Tip_W, 28, Tip_X + 8, Bottom + 7, Tip_W - 16, 22,
         To_Unbounded_String (Clean (Name)), False);
   end Tip;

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
   if not Win.Inside or else Win.Pressed or else Clock - Win.Rest < Tip_Delay or else Focused or else Tab_Tip then
      return;
   end if;
   for I in 1 .. Count loop
      declare
         B : Button renames Controls (I);
      begin
         if B.Y in Toolbar_Top .. Toolbar_Top + 39 and then Under_Pointer (B.X, B.Y, B.Width, B.Height) then
            Tip (Caption (B.Op), B.X, Toolbar_Top + 40);
            return;
         end if;
      end;
   end loop;
end Tooltip;
