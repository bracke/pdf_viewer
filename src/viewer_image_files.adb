with Ada.Characters.Handling;
with Ada.Streams;
with Ada.Unchecked_Deallocation;
with Imagelib.Encoding;
with Jpeglib.Encoding;
with Jpeglib.Images;
with Jpeglib.Results;
with Jpeglib.Streams;
with Zlib;

package body Viewer_Image_Files is

   use type Ada.Streams.Stream_Element_Offset;
   use type Zlib.Status_Code;

   function Ending (Path : String) return String is
   begin
      for I in reverse Path'Range loop
         exit when Path (I) in '/' | '\';
         if Path (I) = '.' then
            return Path (I + 1 .. Path'Last);
         end if;
      end loop;
      return "";
   end Ending;

   function Lower_Ending (Path : String) return String is (Ada.Characters.Handling.To_Lower (Ending (Path)));

   function Is_Image_Path (Path : String) return Boolean is
     (Lower_Ending (Path) = "png" or else Lower_Ending (Path) = "jpg" or else Lower_Ending (Path) = "jpeg"
      or else Lower_Ending (Path) = "tif" or else Lower_Ending (Path) = "tiff");

   function Format_Of (Path : String) return Image_Format is
     (if Lower_Ending (Path) = "png" then PNG
      elsif Lower_Ending (Path) in "jpg" | "jpeg" then JPEG
      else TIFF);

   --  The picture's pixels as RGB, three bytes each, row after row.
   function RGB_Size (Picture : Imagelib.Image) return Natural is (Picture.Width * Picture.Height * 3);

   function As_JPEG (Picture : Imagelib.Image; Ok : out Boolean) return Imagelib.Byte_Array is
      procedure Free is new Ada.Unchecked_Deallocation (Jpeglib.Streams.Byte_Array, Jpeglib.Streams.Byte_Array_Access);
      Size : constant Natural := RGB_Size (Picture);
      Input : Jpeglib.Streams.Byte_Array_Access := new Jpeglib.Streams.Byte_Array (1 .. Size);
      Storage : Jpeglib.Streams.Byte_Array_Access := new Jpeglib.Streams.Byte_Array (1 .. Size + 65_536);
      Target : aliased Jpeglib.Streams.Fixed_Buffer_Destination;
      Coder : Jpeglib.Encoding.Encoder;
      Outcome : Jpeglib.Results.Result;
   begin
      for P in 0 .. Picture.Width * Picture.Height - 1 loop
         for K in 0 .. 2 loop
            Input (1 + 3 * P + K) := Jpeglib.Byte (Picture.Pixels.Element (4 * P + K));
         end loop;
      end loop;
      Jpeglib.Streams.Open (Target, Storage);
      Jpeglib.Encoding.Initialize (Coder, Target'Access, (Preset => Jpeglib.Encoding.Photo_Preset, others => <>));
      Outcome := Jpeglib.Encoding.Encode_Image
        (Coder, (Descriptor => (Width => Jpeglib.Image_Width (Picture.Width),
                                Height => Jpeglib.Image_Height (Picture.Height),
                                Format => Jpeglib.Images.RGB_24,
                                Stride => Jpeglib.Row_Stride (Picture.Width * 3),
                                Accessible_Bytes => Jpeglib.Byte_Count (Size)),
                 Storage => Jpeglib.Streams.Const_Byte_Array_Access (Input)));
      Ok := Jpeglib.Results.Succeeded (Outcome);
      declare
         Last : constant Natural := (if Ok then Natural (Jpeglib.Streams.Offset (Target)) else 0);
         Data : Imagelib.Byte_Array (1 .. Ada.Streams.Stream_Element_Offset (Last));
      begin
         for I in 1 .. Last loop
            Data (Ada.Streams.Stream_Element_Offset (I)) := Ada.Streams.Stream_Element (Storage (I));
         end loop;
         Free (Input);
         Free (Storage);
         return Data;
      end;
   end As_JPEG;

   --  A baseline TIFF: little-endian, one strip of 8-bit RGB, Deflate (compression 8), the resolution in
   --  dots per inch.
   function As_TIFF (Picture : Imagelib.Image; DPI : Resolution; Ok : out Boolean) return Imagelib.Byte_Array is
      type Zlib_Access is access Zlib.Byte_Array;
      procedure Free is new Ada.Unchecked_Deallocation (Zlib.Byte_Array, Zlib_Access);
      Size : constant Natural := RGB_Size (Picture);
      Raw : Zlib_Access := new Zlib.Byte_Array (0 .. Size - 1);
      Status : Zlib.Status_Code;
   begin
      for P in 0 .. Picture.Width * Picture.Height - 1 loop
         for K in 0 .. 2 loop
            Raw (3 * P + K) := Zlib.Byte (Picture.Pixels.Element (4 * P + K));
         end loop;
      end loop;
      declare
         Packed : constant Zlib.Byte_Array := Zlib.Deflate (Raw.all, 6, Status);
         Entries : constant := 13;
         --  Header, the BitsPerSample values, the two resolutions, then the strip, then the directory.
         Header : constant := 8;
         Bits_At : constant := Header;
         X_At : constant := Bits_At + 8;
         Y_At : constant := X_At + 8;
         Strip_At : constant := Y_At + 8;
         Directory_At : constant Natural := Strip_At + Packed'Length + (Packed'Length mod 2);
         Total : constant Natural := Directory_At + 2 + 12 * Entries + 4;
         Data : Imagelib.Byte_Array (1 .. Ada.Streams.Stream_Element_Offset (Total)) := [others => 0];
         At_Byte : Natural := 0;
         procedure Put_8 (V : Natural) is
         begin
            At_Byte := At_Byte + 1;
            Data (Ada.Streams.Stream_Element_Offset (At_Byte)) := Ada.Streams.Stream_Element (V mod 256);
         end Put_8;
         procedure Put_16 (V : Natural) is
         begin
            Put_8 (V mod 256);
            Put_8 (V / 256 mod 256);
         end Put_16;
         procedure Put_32 (V : Natural) is
         begin
            Put_16 (V mod 65_536);
            Put_16 (V / 65_536);
         end Put_32;
         --  A directory entry: tag, type (3 short, 4 long, 5 rational), count, then the value or its offset.
         procedure Field (Tag, Kind, Count, Value : Natural) is
         begin
            Put_16 (Tag);
            Put_16 (Kind);
            Put_32 (Count);
            if Kind = 3 and then Count = 1 then
               Put_16 (Value);
               Put_16 (0);
            else
               Put_32 (Value);
            end if;
         end Field;
      begin
         Free (Raw);
         Ok := Status = Zlib.Ok;
         if not Ok then
            return Data (1 .. 0);
         end if;
         Put_8 (Character'Pos ('I'));
         Put_8 (Character'Pos ('I'));
         Put_16 (42);
         Put_32 (Directory_At);
         Put_16 (8);
         Put_16 (8);
         Put_16 (8);
         Put_16 (0);
         Put_32 (DPI);
         Put_32 (1);
         Put_32 (DPI);
         Put_32 (1);
         for B of Packed loop
            Put_8 (Natural (B));
         end loop;
         At_Byte := Directory_At;
         Put_16 (Entries);
         Field (256, 4, 1, Picture.Width);
         Field (257, 4, 1, Picture.Height);
         Field (258, 3, 3, Bits_At);
         Field (259, 3, 1, 8);
         Field (262, 3, 1, 2);
         Field (273, 4, 1, Strip_At);
         Field (277, 3, 1, 3);
         Field (278, 4, 1, Picture.Height);
         Field (279, 4, 1, Packed'Length);
         Field (282, 5, 1, X_At);
         Field (283, 5, 1, Y_At);
         Field (284, 3, 1, 1);
         Field (296, 3, 1, 2);
         Put_32 (0);
         return Data;
      end;
   end As_TIFF;

   function Encoded
     (Picture : Imagelib.Image; Format : Image_Format; DPI : Resolution; Ok : out Boolean) return Imagelib.Byte_Array
   is
   begin
      Ok := Picture.Width > 0 and then Picture.Height > 0;
      if not Ok then
         return [1 .. 0 => 0];
      end if;
      case Format is
         when PNG =>
            return Imagelib.Encoding.To_PNG (Picture);
         when JPEG =>
            return As_JPEG (Picture, Ok);
         when TIFF =>
            return As_TIFF (Picture, DPI, Ok);
      end case;
   end Encoded;

end Viewer_Image_Files;
