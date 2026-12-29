with Guikit.Segmented;
separate (Viewer_Desktop.Show.Handle)
function Slider_Click return Boolean is
   On_Bar : constant Boolean := not Focused and then Y >= Height - 30;
   --  The layout switcher's cell under the press, as the frame drew the switcher.
   Cell : constant Natural :=
     (if On_Bar and then Layout_Width > 0
      then Guikit.Segmented.Cell_At (Layout_Segments (Text), Layout_X, Layout_Width, 22, X) else 0);
begin
   if Cell > 0 then
      for Step in Mode loop
         exit when Tab.Layout = Mode'Val (Cell - 1);
         Execute (Switch_Mode);
      end loop;
      return True;
   end if;
   Slider_Held := On_Bar and then Slider_Width > 2 * Slider_Pad and then X in Slider_X .. Slider_X + Slider_Width - 1;
   if Slider_Held then
      Slide (X);
   end if;
   return Slider_Held;
end Slider_Click;
