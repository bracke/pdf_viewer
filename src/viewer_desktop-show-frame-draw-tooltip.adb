separate (Viewer_Desktop.Show.Frame.Draw)
procedure Tooltip is
begin
   if not Win.Inside or else Win.Pressed or else Clock - Win.Rest < Tip_Delay or else Focused then
      return;
   end if;
   for I in 1 .. Count loop
      declare
         B : Button renames Controls (I);
      begin
         if B.Y < 40 and then Under_Pointer (B.X, B.Y, B.Width, B.Height) then
            declare
               Name : constant String := Caption (B.Op);
               Tip_W : constant Positive := Natural'Min (Width, Guikit.Utf8.Display_Units (Name) * 9 + 16);
               Tip_X : constant Natural := Natural'Min (B.X, Width - Tip_W);
            begin
               Guikit.Widgets.Draw_Tooltip
                 (Background, Labels, Width, Height, Tip_X, 44, Tip_W, 28, Tip_X + 8, 47, Tip_W - 16, 22,
                  To_Unbounded_String (Clean (Name)), False);
            end;
            return;
         end if;
      end;
   end loop;
end Tooltip;
