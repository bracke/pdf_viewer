with Ada.Command_Line;
with Ada.Text_IO;
with Guikit.Draw; use Guikit.Draw;
with Guikit.Shared_Bytes;
with Guikit.Vulkan; use Guikit.Vulkan;
with Interfaces; use Interfaces;

--  Present through the normal Vulkan pipeline on a windowless swapchain.
procedure Probe_Vulkan is
   Device : Vulkan_Renderer;
   Width : constant := 128;
   Height : constant := 64;
   Status : Vulkan_Status;

   function Pattern (Base : Natural; Alpha : Unsigned_8 := 255) return Guikit.Shared_Bytes.Bytes is
      Bytes : Byte_Vectors.Vector;
   begin
      for Y in 0 .. 7 loop
         for X in 0 .. 15 loop
            Bytes.Append (0);
            Bytes.Append (Unsigned_8 (Base + Y * 16 + X));
            Bytes.Append (0);
            Bytes.Append (Alpha);
         end loop;
      end loop;
      return Guikit.Shared_Bytes.To_Shared (Bytes);
   end Pattern;

   Left : constant Guikit.Shared_Bytes.Bytes := Pattern (0);
   Right : constant Guikit.Shared_Bytes.Bytes := Pattern (128);
   Half : constant Guikit.Shared_Bytes.Bytes := Pattern (128, 128);

   procedure Reject_Excess is
      Bytes : Byte_Vectors.Vector;
      Images : Image_Quad_Vectors.Vector;
      Empty : Rectangle_Command_Vectors.Vector;
   begin
      --  33 visible 1 MiB tiles exceed the byte ceiling before the count ceiling.
      Bytes.Append (0, 1_048_576);
      Images.Append (Image_Quad'(Guikit.Shared_Bytes.To_Shared (Bytes), 512, 512,
                                 (0, 0, 32, 32), (0, 0, Width, Height)), 33);
      declare
         Batch : constant Submission_Batch := Build_Submission
           (Empty, Triangle_Command_Vectors.Empty_Vector, Icon_Command_Vectors.Empty_Vector, Empty,
            (Width => Width, Height => Height, others => <>), Theme_Dark, (others => <>), Images);
      begin
         if Batch.Images /= Image_Budget_Exceeded or else not Batch.Vertices.Is_Empty
           or else Present_Frame (Device, Batch, Width, Height) /= Vulkan_Atlas_Texture_Create_Failed
           or else Atlas_Transfer_Count (Device) /= 0
         then
            raise Program_Error with "over-budget submission";
         end if;
      end;
   end Reject_Excess;

   procedure Frame (Step : Positive) is
      Images : Image_Quad_Vectors.Vector;
      Background, Overlay : Rectangle_Command_Vectors.Vector;
      Top : constant Natural := (if Step = 2 then 12 else 8);
      View : constant Image_Rectangle := (12, Top + 2, 56, 12);
      Empty : constant Boolean := Step = 4;
      Swap : constant Boolean := Step = 3;
      function Pixel (X, Y : Natural) return Unsigned_32 is (Readback_Pixel (Device, X, Y));
      procedure Check_Pixels is
      begin
         for Y in 0 .. Height - 1 loop
            for X in 0 .. Width - 1 loop
               declare
                  Expected : Unsigned_32 := Pixel (0, 0);
               begin
                  if X in 32 .. 35 and then Y in Top .. Top + 15 then
                     Expected := Pixel (32, Top);
                  elsif not Empty and then X = 80 and then Y = 8 then
                     Expected := 16#00BC00FF#;
                  elsif not Empty and then X in 12 .. 67 and then Y in Top + 2 .. Top + 13 then
                     Expected := 255 + 65536 * Unsigned_32
                       ((if (X >= 40) xor Swap then 128 else 0) + (Y - Top) / 2 * 16 + (X - 8) / 2 mod 16);
                  end if;
                  if Pixel (X, Y) /= Expected then
                     raise Program_Error with "frame" & Step'Image & " pixel" & X'Image & Y'Image
                       & " expected" & Expected'Image & " got" & Pixel (X, Y)'Image;
                  end if;
               end;
            end loop;
         end loop;
      end Check_Pixels;

   begin
      Background.Append (Rectangle_Command'(0, 0, Width, Height, Canvas_Color));
      Overlay.Append (Rectangle_Command'(32, Top, 4, 16, Toolbar_Color));
      if not Empty then
         Images.Append (Image_Quad'((if Swap then Right else Left), 16, 8, (8, Top, 32, 16), View));
         Images.Append (Image_Quad'((if Swap then Left else Right), 16, 8, (40, Top, 32, 16), View));
         --  Half-alpha green over opaque black. Use the first and last texels.
         Images.Append (Image_Quad'(Left, 16, 8, (80, 8, 16, 8), (80, 8, 1, 1)));
         Images.Append (Image_Quad'(Half, 16, 8, (65, 1, 16, 8), (80, 8, 1, 1)));
      end if;
      declare
         Batch : constant Submission_Batch := Build_Submission
           (Background, Triangle_Command_Vectors.Empty_Vector, Icon_Command_Vectors.Empty_Vector, Overlay,
            (Width => Width, Height => Height, Main_Width => Width, Main_Height => Height, others => <>),
            Theme_Dark, (others => <>), Images);
      begin
         Status := Present_Frame (Device, Batch, Width, Height);
         if Status /= Vulkan_Presented then
            raise Program_Error with Status'Image;
         end if;
      end;
      Settle_Readback (Device);
      if Atlas_Transfer_Count (Device) /= (if Step in 3 | 4 then 2 else 1) then
         raise Program_Error with "unexpected atlas transfer count on frame" & Step'Image;
      end if;
      if Pixel (0, 0) = 0 or else Pixel (32, Top) = Pixel (0, 0) then
         raise Program_Error with "missing background or overlay";
      end if;
      Check_Pixels;
   end Frame;
begin
   for Step in 1 .. 5 loop
      if Step in 1 | 5 then
         Status := Initialize_Headless (Device, Width, Height);
         if Step = 1 and then Status = Vulkan_Surface_Unsupported then
            Ada.Command_Line.Set_Exit_Status (77);
            return;
         elsif Status /= Vulkan_Swapchain_Ready then
            raise Program_Error with Status'Image;
         end if;
         Ada.Text_IO.Put_Line (Device_Name (Device));
         Set_Readback_Enabled (Device, True);
         Reject_Excess;
      end if;
      Frame (Step);
      if Step in 4 | 5 then
         Shutdown (Device);
      end if;
   end loop;
   Ada.Text_IO.Put_Line ("PASS Vulkan budget, 2x tiles, overlay, alpha, pan, replacement, removal and recreation");
exception
   when others =>  --  AQ: audited exception boundary. Shut down the Vulkan device and propagate.
      Shutdown (Device);
      raise;
end Probe_Vulkan;
