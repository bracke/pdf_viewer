with Ada.Unchecked_Deallocation;
with Interfaces;
with Pdflib.Diagnostics;
with Viewer_Details;

package body Viewer_Media is
   use Ada.Strings.Unbounded;
   use type Ada.Streams.Stream_Element_Offset;
   use type Pdflib.Status;
   use type Pdflib.Media.Sound_Encoding;
   use type Interfaces.Unsigned_32;

   procedure Free_Bytes is new Ada.Unchecked_Deallocation (Bytes, Bytes_Access);

   procedure Free (Data : in out Bytes_Access) is
   begin
      Free_Bytes (Data);
   end Free;

   procedure Release (Item : in out Prepared) is
   begin
      Free (Item.Video);
      Free (Item.Wave);
      Item := (others => <>);
   end Release;

   procedure Read
     (Doc : Pdflib.Documents.Document; Cancel : Pdflib.Cancellation.Token_Access; Value : out Lists.Vector;
      Partial : out Boolean)
   is
      Found : Pdflib.Media.Media_List;
      Log : Pdflib.Diagnostics.Diagnostic_List;
      Code : Pdflib.Status;
   begin
      Value.Clear;
      Pdflib.Media.Get_Media (Doc, Found, Log, Code, Cancel);
      Partial := Code /= Pdflib.Success or else Found.Length > Most_Media;
      if Code /= Pdflib.Success then
         return;
      end if;
      for I in 1 .. Natural'Min (Found.Length, Most_Media) loop
         declare
            Info : constant Pdflib.Media.Media_Info := Found.Element (I);
         begin
            Value.Append
              (Summary'(Index => I, Kind => Info.Kind, Name => Viewer_Details.Safe (Info.Name),
                        Media_Type => Viewer_Details.Safe (Info.Media_Type),
                        Description => Viewer_Details.Safe (Info.Description),
                        Location => Viewer_Details.Safe (Info.Location), Page => Info.Page, Placed => Info.Placed,
                        Rect => Info.Rect, Embedded => Info.Embedded, Format => Info.Format));
         end;
      end loop;
   end Read;

   function To_Bytes (Data : Byte_Vectors.Vector) return Bytes_Access is
      Result : constant Bytes_Access := new Bytes (1 .. Ada.Streams.Stream_Element_Offset (Data.Length));
   begin
      for I in Result'Range loop
         Result (I) := Data (Positive (I));
      end loop;
      return Result;
   end To_Bytes;

   --  Two little-endian bytes of a 16-bit sample.
   procedure Put_Sample (Into : in out Byte_Vectors.Vector; Value : Integer) is
      Unsigned : constant Natural := (if Value < 0 then Value + 65_536 else Value);
   begin
      Into.Append (Ada.Streams.Stream_Element (Unsigned mod 256));
      Into.Append (Ada.Streams.Stream_Element (Unsigned / 256));
   end Put_Sample;

   --  G.711 mu-law (ITU-T G.711, table 2a) to a 16-bit sample.
   function Mu_Law (Code : Natural) return Integer is
      Inverted : constant Natural := 255 - Code;
      Exponent : constant Natural := (Inverted / 16) mod 8;
      Mantissa : constant Natural := Inverted mod 16;
      Value    : constant Integer := ((Mantissa * 8 + 132) * 2 ** Exponent) - 132;
   begin
      return (if Inverted >= 128 then -Value else Value);
   end Mu_Law;

   --  G.711 A-law (ITU-T G.711, table 1a) to a 16-bit sample.
   function A_Law (Code : Natural) return Integer is
      Toggled  : constant Natural := Natural (Interfaces.Unsigned_32 (Code) xor 16#55#);
      Exponent : constant Natural := (Toggled / 16) mod 8;
      Mantissa : constant Natural := Toggled mod 16;
      Value    : constant Integer :=
        (if Exponent = 0 then Mantissa * 16 + 8 else (Mantissa * 16 + 264) * 2 ** (Exponent - 1));
   begin
      return (if Toggled >= 128 then Value else -Value);
   end A_Law;

   procedure Decode_Sound (Format : Pdflib.Media.Sound_Format; Data : Bytes; Output : in out Byte_Vectors.Vector) is
      Bits : constant Positive := (if Format.Encoding in Pdflib.Media.Mu_Law | Pdflib.Media.A_Law then 8
                                   else Format.Bits);
      Total : constant Long_Long_Integer := Long_Long_Integer (Data'Length) * 8 / Long_Long_Integer (Bits);
      Count : constant Long_Long_Integer :=
        Long_Long_Integer'Min (Total - Total mod Long_Long_Integer (Format.Channels), Most_Bytes / 2);
      Bit : Long_Long_Integer := 0;

      --  The next Bits bits, high bit first.
      function Next return Long_Long_Integer is
         Value : Long_Long_Integer := 0;
      begin
         for K in 1 .. Bits loop
            declare
               Octet : constant Natural :=
                 Natural (Data (Data'First + Ada.Streams.Stream_Element_Offset (Bit / 8)));
            begin
               Value := Value * 2 + Long_Long_Integer ((Octet / 2 ** (7 - Natural (Bit mod 8))) mod 2);
            end;
            Bit := Bit + 1;
         end loop;
         return Value;
      end Next;

      --  A signed value of Bits bits scaled to 16 bits.
      function Scaled (Value : Long_Long_Integer) return Integer is
        (if Bits >= 16 then Integer (Value / 2 ** (Bits - 16)) else Integer (Value * 2 ** (16 - Bits)));
   begin
      Output.Reserve_Capacity (Ada.Containers.Count_Type (Long_Long_Integer'Max (0, Count) * 2));
      for K in 1 .. Count loop
         declare
            Value : constant Long_Long_Integer := Next;
            Half  : constant Long_Long_Integer := 2 ** (Bits - 1);
         begin
            case Format.Encoding is
               when Pdflib.Media.Raw => Put_Sample (Output, Scaled (Value - Half));
               when Pdflib.Media.Signed =>
                  Put_Sample (Output, Scaled (if Value >= Half then Value - 2 * Half else Value));
               when Pdflib.Media.Mu_Law => Put_Sample (Output, Mu_Law (Natural (Value)));
               when Pdflib.Media.A_Law => Put_Sample (Output, A_Law (Natural (Value)));
            end case;
         end;
      end loop;
   end Decode_Sound;

   function Sound_Samples (Format : Pdflib.Media.Sound_Format; Data : Bytes) return Bytes is
      Output : Byte_Vectors.Vector;
   begin
      Decode_Sound (Format, Data, Output);
      return [for I in 1 .. Ada.Streams.Stream_Element_Offset (Output.Length) => Output (Positive (I))];
   end Sound_Samples;

   function Wave_Of (Samples : Byte_Vectors.Vector; Rate, Channels : Positive) return Bytes_Access is
      Size : constant Ada.Streams.Stream_Element_Offset := Ada.Streams.Stream_Element_Offset (Samples.Length);
      Owned : constant Bytes_Access := new Bytes (1 .. 44 + Size);
      Result : Bytes renames Owned.all;
      procedure Text (At_Index : Ada.Streams.Stream_Element_Offset; Value : String) is
      begin
         for K in Value'Range loop
            Result (At_Index + Ada.Streams.Stream_Element_Offset (K - Value'First)) := Character'Pos (Value (K));
         end loop;
      end Text;
      procedure Word (At_Index : Ada.Streams.Stream_Element_Offset; Value : Interfaces.Unsigned_32; Size : Positive)
      is
         Rest : Interfaces.Unsigned_32 := Value;
      begin
         for K in 0 .. Size - 1 loop
            Result (At_Index + Ada.Streams.Stream_Element_Offset (K)) := Ada.Streams.Stream_Element (Rest mod 256);
            Rest := Rest / 256;
         end loop;
      end Word;
      Block : constant Interfaces.Unsigned_32 := Interfaces.Unsigned_32 (Channels) * 2;
   begin
      Text (1, "RIFF");
      Word (5, Interfaces.Unsigned_32 (36 + Size), 4);
      Text (9, "WAVEfmt ");
      Word (17, 16, 4);
      Word (21, 1, 2);
      Word (23, Interfaces.Unsigned_32 (Channels), 2);
      Word (25, Interfaces.Unsigned_32 (Rate), 4);
      Word (29, Interfaces.Unsigned_32 (Rate) * Block, 4);
      Word (33, Block, 2);
      Word (35, 16, 2);
      Text (37, "data");
      Word (41, Interfaces.Unsigned_32 (Size), 4);
      for I in 1 .. Size loop
         Result (44 + I) := Samples (Positive (I));
      end loop;
      return Owned;
   end Wave_Of;

   function Wave_File (Samples : Bytes; Rate, Channels : Positive) return Bytes is
      Data : Byte_Vectors.Vector;
      Owned : Bytes_Access;
   begin
      for B of Samples loop
         Data.Append (B);
      end loop;
      Owned := Wave_Of (Data, Rate, Channels);
      return Result : constant Bytes := Owned.all do
         Free (Owned);
      end return;
   end Wave_File;

end Viewer_Media;
