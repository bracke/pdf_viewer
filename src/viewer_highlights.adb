with Interfaces;
with Ada.Containers;
with Guikit.Shared_Bytes;
with Pdflib.Geometry;
with Pdflib.Text;
package body Viewer_Highlights is
   use Guikit.Draw;
   use Pdflib.Geometry;
   procedure Draw
     (Boxes : Viewer_Text.Regions.Vector; Page : Positive; Mapping : Viewer_Layout.Placement;
      Clip : Image_Rectangle; Images : in out Image_Quad_Vectors.Vector;
      Limited_Output : out Boolean; Budget : Natural := 20; Tints : Colors := []; Opaque : Boolean := False)
   is
      type RGBA is array (1 .. 4) of Interfaces.Unsigned_8;
      Shown : constant array (Ink) of RGBA :=
        [for I in Ink => [Interfaces.Unsigned_8 (Palette (I) (1)), Interfaces.Unsigned_8 (Palette (I) (2)),
                          Interfaces.Unsigned_8 (Palette (I) (3)), 105]];
      Tint : RGBA := (if Opaque then [255, 252, 226, 255] else [52, 181, 240, 96]);
      type Patch is record
         X, Y : Integer := 0;
         Pixels : Byte_Vectors.Vector;
      end record;
      Tiles : array (1 .. Natural'Min (20, Budget)) of Patch;
      Count : Natural := 0;
      Work : Natural := 0;
      procedure Fill (L, R, Y : Natural) is
         X : Natural := L;
         Top : constant Natural := Y / 256 * 256;
      begin
         while X < R loop
            declare
               Left : constant Natural := X / 256 * 256;
               I : Positive := 1;
            begin
               while I <= Count and then (Tiles (I).X /= Left or else Tiles (I).Y /= Top) loop
                  I := I + 1;
               end loop;
               if I > Count then
                  if Count = Tiles'Length then
                     Limited_Output := True;
                     return;
                  end if;
                  Count := I;
                  Tiles (I).X := Left;
                  Tiles (I).Y := Top;
                  Tiles (I).Pixels.Append (0, Ada.Containers.Count_Type (256 * 256 * 4));
               end if;
               while X < R and then X < Left + 256 loop
                  declare
                     J : constant Natural := ((Y - Top) * 256 + X - Left) * 4;
                     P : Byte_Vectors.Vector renames Tiles (I).Pixels;
                  begin
                     for K in Tint'Range loop
                        P.Replace_Element (J + K, Tint (K));
                     end loop;
                  end;
                  X := X + 1;
               end loop;
            end;
         end loop;
      end Fill;
      procedure Raster (Box : Pdflib.Text.Quad) is
         Q : Pdflib.Text.Quad;
         Min_Y : Long_Float := Long_Float (Clip.Y + Clip.Height);
         Max_Y : Long_Float := Long_Float (Clip.Y);
      begin
         for I in Q'Range loop
            Q (I) := Viewer_Layout.Forward (Mapping, Box (I));
            Min_Y := Long_Float'Min (Min_Y, Q (I).Y);
            Max_Y := Long_Float'Max (Max_Y, Q (I).Y);
         end loop;
         for Y in Integer (Long_Float'Max (Long_Float (Clip.Y), Min_Y))
           .. Integer (Long_Float'Min (Long_Float (Clip.Y + Clip.Height), Max_Y)) - 1
         loop
            declare
               H : constant Long_Float := Long_Float (Y) + 0.5;
               L : Long_Float := Long_Float (Clip.X + Clip.Width);
               R : Long_Float := Long_Float (Clip.X);
            begin
               for I in Q'Range loop
                  declare
                     A : Point renames Q (I);
                     B : Point renames Q (I mod 4 + 1);
                  begin
                     if (A.Y <= H) /= (B.Y <= H) then
                        declare
                           X : constant Long_Float := A.X + (B.X - A.X) * ((H - A.Y) / (B.Y - A.Y));
                        begin
                           L := Long_Float'Min (L, X);
                           R := Long_Float'Max (R, X);
                        end;
                     end if;
                  end;
               end loop;
               L := Long_Float'Max (L, Long_Float (Clip.X));
               R := Long_Float'Min (R, Long_Float (Clip.X + Clip.Width));
               Work := Work + 1 + Natural (Long_Float'Max (0.0, R - L));
               if Work > 4_194_304 then
                  Limited_Output := True;
                  return;
               elsif L < R then
                  Fill (Natural (L), Natural (R), Y);
                  exit when Limited_Output;
               end if;
            end;
         end loop;
      end Raster;
   begin
      Limited_Output := False;
      for I in 1 .. Boxes.Last_Index loop
         if Boxes (I).Page = Page then
            if Tints'Length /= 0 and then not Opaque then
               Tint := Shown (Tints (Tints'First + (I - 1)));
            end if;
            Raster (Boxes (I).Box);
            exit when Limited_Output;
         end if;
      end loop;
      for I in 1 .. Count loop
         Images.Append (Image_Quad'(Guikit.Shared_Bytes.To_Shared (Tiles (I).Pixels), 256, 256,
                        (Tiles (I).X, Tiles (I).Y, 256, 256), Clip));
      end loop;
   end Draw;
end Viewer_Highlights;
