with Ada.Text_IO;
with Ada.Strings.Unbounded;
with Guikit.Draw; use Guikit.Draw;
with Guikit.Shared_Bytes;
with Guikit.Vulkan;
with Interfaces;
with Pdflib.Rendering;

--  Check exact RGBA transfer from a rendered tile to the Guikit submission.
procedure Probe_Image (Surface : Pdflib.Rendering.Surface) is
   package GPU renames Guikit.Vulkan;
   use type Ada.Strings.Unbounded.Unbounded_String, Interfaces.Unsigned_8, GPU.Image_Status;
   Pixels : Byte_Vectors.Vector;
   Images : Image_Quad_Vectors.Vector;
   W : constant Positive := Surface.Width;
   H : constant Positive := Surface.Height;

   function Batch return GPU.Submission_Batch is
     (GPU.Build_Submission
        (Rectangle_Command_Vectors.Empty_Vector, Triangle_Command_Vectors.Empty_Vector,
         Icon_Command_Vectors.Empty_Vector, Rectangle_Command_Vectors.Empty_Vector,
         (Width => 256, Height => 256, Main_Width => 256, Main_Height => 256, others => <>),
         Theme_Dark, (others => <>), Images));
begin
   if W /= 60 or else H /= 42 or else Surface.Stride /= 4 * W then
      raise Program_Error with "unexpected JPX scan";
   end if;
   for Value of Surface.Bytes loop
      Pixels.Append (Value);
   end loop;
   declare
      Shared : constant Guikit.Shared_Bytes.Bytes := Guikit.Shared_Bytes.To_Shared (Pixels);
   begin
      for I in 0 .. 1 loop
         Images.Append (Image_Quad'(Shared, W, H, (I * 120, 0, 120, 84), (8, 8, 224, 68)));
      end loop;
   end;
   declare
      A : constant GPU.Submission_Batch := Batch;
      procedure Check_Corners is
      begin
         if A.Images /= GPU.Image_Ready or else A.Icon_Quad_Count /= 2 or else A.Icon_Vertex_Count /= 12
           or else A.Vertices (1).X /= -0.9375 or else A.Vertices (1).Y /= 0.9375
           or else A.Vertices (3).X /= A.Vertices (7).X or else A.Vertices (3).Y /= 0.40625
           or else A.Vertices (9).X /= 0.8125
         then
            raise Program_Error with "clipped adjacent tiles";
         end if;
      end Check_Corners;

      procedure Check_Colors is
      begin
         for Y in 0 .. H - 1 loop
            for X in 0 .. W - 1 loop
               declare
                  Pixel : constant Pdflib.Rendering.Pixel_Value := Surface.Pixel (X, Y);
                  Start : constant Positive := 1 + 4 * (Y * A.Icon_Atlas_Width + X);
               begin
                  if Pixel.A /= 255 or else A.Icon_Atlas_Pixels.Element (Start) /= Pixel.R
                    or else A.Icon_Atlas_Pixels.Element (Start + 1) /= Pixel.G
                    or else A.Icon_Atlas_Pixels.Element (Start + 2) /= Pixel.B
                    or else A.Icon_Atlas_Pixels.Element (Start + 3) /= Pixel.A
                  then
                     raise Program_Error with "RGBA transfer";
                  end if;
               end;
            end loop;
         end loop;
      end Check_Colors;

   begin

      Check_Corners;

      Check_Colors;
      Images (1).Clip.X := 12;
      if Batch.Icon_Atlas_Signature /= A.Icon_Atlas_Signature then
         raise Program_Error with "clip changed upload identity";
      end if;
      Images.Delete_Last;
      if Batch.Icon_Quad_Count /= 1 then
         raise Program_Error with "tile removal";
      end if;
      Images (1).Width := 2049;
      if Batch.Images /= GPU.Invalid_Image then
         raise Program_Error with "oversized image accepted";
      end if;
   end;
   Ada.Text_IO.Put_Line ("PASS exact PDF RGBA, adjacent 2x tiles, four-edge clip, reuse, removal and refusal");
end Probe_Image;
