separate (Viewer_Desktop.Show.Frame.Draw)
procedure Media_Frame is
   Pixels : Guikit.Shared_Bytes.Bytes;
   Frame_Width, Frame_Height : Natural;
   Box_X, Box_Y, Box_Width, Box_Height : Long_Float;

   --  Whether this tab's page shows the video that plays.
   function Shown return Boolean is
     (Play_Slot /= 0 and then Play_Slot = Tab.Slot and then Play_Source = Tab.Source
      and then Viewer_Players.Has_Video (Player) and then Tab.Mapping.Width > 0
      and then (not Play_Item.Placed or else Play_Item.Page = Tab.Page));

   --  Whether a frame of this size, placed in the box, can be drawn.
   function Drawable (Width, Height : Long_Float) return Boolean is
     (Width >= 1.0 and then Height >= 1.0 and then Width < 100_000.0 and then abs Box_X < 100_000.0
      and then abs Box_Y < 100_000.0);
begin
   if not Shown then
      return;
   end if;
   Viewer_Players.Frame (Player, Pixels, Frame_Width, Frame_Height);
   if Frame_Width = 0 or else Frame_Height = 0 then
      return;
   elsif Play_Item.Placed then
      declare
         A : constant Geometry.Point := Forward (Tab.Mapping, Play_Item.Rect.Lower_Left);
         B : constant Geometry.Point := Forward (Tab.Mapping, Play_Item.Rect.Upper_Right);
      begin
         Box_X := Long_Float'Min (A.X, B.X);
         Box_Y := Long_Float'Min (A.Y, B.Y);
         Box_Width := abs (B.X - A.X);
         Box_Height := abs (B.Y - A.Y);
      end;
   else
      Box_Width := Long_Float (CW) * 0.6;
      Box_Height := Long_Float (CH) * 0.6;
      Box_X := Long_Float (Left_Edge) + (Long_Float (CW) - Box_Width) / 2.0;
      Box_Y := Long_Float (Top) + (Long_Float (CH) - Box_Height) / 2.0;
   end if;
   declare
      Fit : constant Long_Float :=
        Long_Float'Min (Box_Width / Long_Float (Frame_Width), Box_Height / Long_Float (Frame_Height));
      Shown_Width : constant Long_Float := Long_Float (Frame_Width) * Fit;
      Shown_Height : constant Long_Float := Long_Float (Frame_Height) * Fit;
   begin
      if Drawable (Shown_Width, Shown_Height) then
         Images.Append
           (Image_Quad'(Pixels, Frame_Width, Frame_Height,
                        (Integer (Box_X + (Box_Width - Shown_Width) / 2.0),
                         Integer (Box_Y + (Box_Height - Shown_Height) / 2.0),
                         Natural (Shown_Width), Natural (Shown_Height)), Clip));
      end if;
   end;
end Media_Frame;
