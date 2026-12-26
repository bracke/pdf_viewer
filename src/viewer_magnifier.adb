with Guikit.Shared_Bytes;
package body Viewer_Magnifier is
   use Guikit.Draw;

   function Meet (A, B : Image_Rectangle) return Image_Rectangle is
      L : constant Integer := Integer'Max (A.X, B.X);
      T : constant Integer := Integer'Max (A.Y, B.Y);
      R : constant Integer := Integer'Min (A.X + A.Width, B.X + B.Width);
      D : constant Integer := Integer'Min (A.Y + A.Height, B.Y + B.Height);
   begin
      return (if R <= L or else D <= T then (others => <>) else (L, T, R - L, D - T));
   end Meet;

   procedure Doubled (Factor, Scale, Zoom_Limit, Density_Limit : Long_Float; Zoom, Density : out Long_Float;
                      Possible : out Boolean) is
   begin
      Zoom := Factor;
      Density := Scale;
      if 2.0 * Factor <= Zoom_Limit then
         Zoom := 2.0 * Factor;
      else
         Density := 2.0 * Scale;
      end if;
      Possible := Zoom <= Zoom_Limit and then Density <= Density_Limit;
   end Doubled;

   function Lens (X, Y : Integer; Size : Positive; Area : Image_Rectangle) return Image_Rectangle is
     (if X not in Area.X .. Area.X + Area.Width - 1 or else Y not in Area.Y .. Area.Y + Area.Height - 1
      then (others => <>)
      else Meet ((X - Size / 2, Y - Size / 2, Size, Size), Area));

   function Cells (Inner : Image_Rectangle; X, Y : Integer; Page : Image_Rectangle; Edge : Positive)
                   return Cell_Range
   is
      OX : constant Integer := X + 2 * (Page.X - X);
      OY : constant Integer := Y + 2 * (Page.Y - Y);
      L : constant Integer := Integer'Max (0, Inner.X - OX);
      T : constant Integer := Integer'Max (0, Inner.Y - OY);
      R : constant Integer := Integer'Min (2 * Page.Width, Inner.X + Inner.Width - OX);
      B : constant Integer := Integer'Min (2 * Page.Height, Inner.Y + Inner.Height - OY);
   begin
      if Inner.Width = 0 or else R <= L or else B <= T then
         return (others => <>);
      end if;
      return (True, L / Edge, (R - 1) / Edge, T / Edge, (B - 1) / Edge, OX, OY);
   end Cells;

   --  One mid-grey pixel, stretched into the lens frame.
   function Frame_Pixel return Guikit.Shared_Bytes.Bytes is
      Pixel : Guikit.Shared_Bytes.Byte_Vectors.Vector;
   begin
      Pixel.Append (128, 3);
      Pixel.Append (255);
      return Guikit.Shared_Bytes.To_Shared (Pixel);
   end Frame_Pixel;

   procedure Draw
     (Images : in out Image_Quad_Vectors.Vector; First : Positive; X, Y : Integer; Size : Positive;
      Area : Image_Rectangle; Border : Natural)
   is
      Inner : constant Image_Rectangle := Lens (X, Y, Size, Area);
      Last : constant Natural := Images.Last_Index;
      Count : Natural := 0;
   begin
      if Inner.Width = 0 then
         return;
      end if;
      Images.Append (Image_Quad'(Frame_Pixel, 1, 1, (Inner.X - Border, Inner.Y - Border, Inner.Width + 2 * Border,
                                                     Inner.Height + 2 * Border), Area));
      for I in First .. Last loop
         exit when Count = Most_Images;
         declare
            Q : constant Image_Quad := Images (I);
            D : constant Image_Rectangle := Q.Destination;
            Seen : constant Image_Rectangle :=
              Meet (Q.Clip, (X - Size / 4, Y - Size / 4, Size / 2 + 1, Size / 2 + 1));
         begin
            if Meet (Seen, D).Width > 0 then
               Images.Append (Image_Quad'(Q.Pixels, Q.Width, Q.Height,
                                          (X + 2 * (D.X - X), Y + 2 * (D.Y - Y), 2 * D.Width, 2 * D.Height),
                                          Meet (Inner, (X + 2 * (Seen.X - X), Y + 2 * (Seen.Y - Y),
                                                        2 * Seen.Width, 2 * Seen.Height))));
               Count := Count + 1;
            end if;
         end;
      end loop;
   end Draw;
end Viewer_Magnifier;
