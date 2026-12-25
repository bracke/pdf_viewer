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

   function Lens (X, Y : Integer; Size : Positive; Area : Image_Rectangle) return Image_Rectangle is
     (if X not in Area.X .. Area.X + Area.Width - 1 or else Y not in Area.Y .. Area.Y + Area.Height - 1
      then (others => <>)
      else Meet ((X - Size / 2, Y - Size / 2, Size, Size), Area));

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
