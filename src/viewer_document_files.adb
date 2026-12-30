with Ada.Characters.Handling;
with Ada.Containers.Generic_Array_Sort;
with Ada.Strings.Unbounded;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Ada.Strings.Wide_Wide_Unbounded;
with Interfaces;
with Pdflib.Geometry;
with Zlib;

package body Viewer_Document_Files is

   use Ada.Strings.Unbounded;
   use Ada.Strings.Wide_Wide_Unbounded;
   use type Interfaces.Unsigned_32;
   use type Zlib.Status_Code;

   function UTF_8 (Text : Wide_Wide_String) return String is
     (Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Text));

   --  The ending after the last full stop of the last part of a path, in lower case.
   function Ending (Path : String) return String is
   begin
      for I in reverse Path'Range loop
         exit when Path (I) in '/' | '\';
         if Path (I) = '.' then
            return Ada.Characters.Handling.To_Lower (Path (I + 1 .. Path'Last));
         end if;
      end loop;
      return "";
   end Ending;

   function Is_Text_Path (Path : String) return Boolean is
     (Ending (Path) = "txt" or else Ending (Path) = "html" or else Ending (Path) = "htm"
      or else Ending (Path) = "rtf" or else Ending (Path) = "docx");

   function Format_Of (Path : String) return Text_Format is
     (if Ending (Path) = "txt" then Plain elsif Ending (Path) in "html" | "htm" then HTML
      elsif Ending (Path) = "rtf" then RTF else DOCX);

   --  Layout.

   type Height_Array is array (Positive range <>) of Long_Float;
   procedure Sort is new Ada.Containers.Generic_Array_Sort (Positive, Long_Float, Height_Array);

   function Height (R : Pdflib.Geometry.Rectangle) return Long_Float is
     (abs (Long_Float (R.Upper_Right.Y) - Long_Float (R.Lower_Left.Y)));

   function Middle (R : Pdflib.Geometry.Rectangle) return Long_Float is
     ((Long_Float (R.Upper_Right.Y) + Long_Float (R.Lower_Left.Y)) / 2.0);

   function Is_Space (C : Wide_Wide_Character) return Boolean is
     (C in ' ' | Wide_Wide_Character'Val (9) | Wide_Wide_Character'Val (10) | Wide_Wide_Character'Val (13)
      | Wide_Wide_Character'Val (16#A0#));

   function Trimmed (Text : Wide_Wide_String) return Wide_Wide_String is
      First : Positive := Text'First;
      Last : Natural := Text'Last;
   begin
      while First <= Last and then Is_Space (Text (First)) loop
         First := First + 1;
      end loop;
      while Last >= First and then Is_Space (Text (Last)) loop
         Last := Last - 1;
      end loop;
      return Text (First .. Last);
   end Trimmed;

   procedure Add_Page (Data : Pdflib.Text.Extracted_Text; Blocks : in out Block_Vectors.Vector) is
      Count : constant Natural := Pdflib.Text.Line_Count (Data);
      All_Text : constant Wide_Wide_String := Pdflib.Text.Text (Data);
      Heights : Height_Array (1 .. Count);
      Body_Height : Long_Float := 0.0;
      Current : Unbounded_Wide_Wide_String;
      Kind : Block_Kind := Paragraph;
      Previous : Pdflib.Text.Text_Line;
      Have_Previous : Boolean := False;

      function Kind_Of (H : Long_Float) return Block_Kind is
        (if Body_Height <= 0.0 then Paragraph elsif H >= 1.6 * Body_Height then Title
         elsif H >= 1.25 * Body_Height then Heading else Paragraph);

      procedure Finish is
      begin
         if Length (Current) > 0 then
            declare
               Text : constant Wide_Wide_String := To_Wide_Wide_String (Current);
            begin
               Blocks.Append (Block'(Size => Text'Length, Kind => Kind, Text => Text));
            end;
         end if;
         Current := Null_Unbounded_Wide_Wide_String;
      end Finish;
   begin
      if not Blocks.Is_Empty then
         Blocks.Append (Block'(Size => 0, Kind => Page_Break, Text => ""));
      end if;
      if Count = 0 then
         return;
      end if;
      for I in 1 .. Count loop
         Heights (I) := Height (Pdflib.Text.Line (Data, I).Bounds);
      end loop;
      Sort (Heights);
      Body_Height := Heights ((Count + 1) / 2);
      for I in 1 .. Count loop
         declare
            L : constant Pdflib.Text.Text_Line := Pdflib.Text.Line (Data, I);
            Text : constant Wide_Wide_String :=
              (if L.Text_First <= L.Text_Last and then L.Text_Last <= All_Text'Last
               then Trimmed (All_Text (L.Text_First .. L.Text_Last)) else "");
            H : constant Long_Float := Height (L.Bounds);
            This_Kind : constant Block_Kind := Kind_Of (H);
            Gap : constant Long_Float :=
              (if Have_Previous
               then abs (Middle (L.Bounds) - Middle (Previous.Bounds)) - (H + Height (Previous.Bounds)) / 2.0
               else 0.0);
            Same_Size : constant Boolean :=
              Have_Previous and then abs (H - Height (Previous.Bounds)) <= 0.15 * Long_Float'Max (H, 1.0);
         begin
            if Text'Length > 0 then
               if not Have_Previous or else not Same_Size or else This_Kind /= Kind
                 or else Gap > 0.8 * Long_Float'Max (H, 1.0)
               then
                  Finish;
                  Kind := This_Kind;
               elsif Length (Current) > 0 then
                  if Element (Current, Length (Current)) = '-' and then Length (Current) > 1
                    and then Element (Current, Length (Current) - 1) not in ' ' | '-'
                  then
                     Delete (Current, Length (Current), Length (Current));
                  else
                     Append (Current, ' ');
                  end if;
               end if;
               Append (Current, Text);
               Previous := L;
               Have_Previous := True;
            end if;
         end;
      end loop;
      Finish;
   end Add_Page;

   --  Writing.

   --  Whether a text's first strong letter is written right to left.
   function Right_To_Left (Text : Wide_Wide_String) return Boolean is
   begin
      for C of Text loop
         case Wide_Wide_Character'Pos (C) is
            when 16#0590# .. 16#08FF# | 16#FB1D# .. 16#FDFF# | 16#FE70# .. 16#FEFF# =>
               return True;
            when Character'Pos ('A') .. Character'Pos ('Z') | Character'Pos ('a') .. Character'Pos ('z')
               | 16#C0# .. 16#058F# =>
               return False;
            when others =>
               null;
         end case;
      end loop;
      return False;
   end Right_To_Left;

   --  Text for XML and HTML: markup characters escaped, controls XML forbids left out.
   function Escaped (Text : Wide_Wide_String) return String is
      Result : Unbounded_String;
   begin
      for C of Text loop
         case C is
            when '&' => Append (Result, "&amp;");
            when '<' => Append (Result, "&lt;");
            when '>' => Append (Result, "&gt;");
            when '"' => Append (Result, "&quot;");
            when others =>
               if Wide_Wide_Character'Pos (C) >= 16#20# or else C = Wide_Wide_Character'Val (9) then
                  Append (Result, UTF_8 ([1 => C]));
               end if;
         end case;
      end loop;
      return To_String (Result);
   end Escaped;

   --  UTF-8 bytes with markup characters escaped.
   function Escaped_Bytes (Text : String) return String is
      Result : Unbounded_String;
   begin
      for C of Text loop
         case C is
            when '&' => Append (Result, "&amp;");
            when '<' => Append (Result, "&lt;");
            when '>' => Append (Result, "&gt;");
            when '"' => Append (Result, "&quot;");
            when others =>
               if Character'Pos (C) >= 16#20# then
                  Append (Result, C);
               end if;
         end case;
      end loop;
      return To_String (Result);
   end Escaped_Bytes;

   function Image (N : Integer) return String is
      S : constant String := N'Image;
   begin
      return (if S (S'First) = ' ' then S (S'First + 1 .. S'Last) else S);
   end Image;

   function As_HTML (Blocks : Block_Vectors.Vector; Name : String) return String is
      Result : Unbounded_String;
      LF : constant Character := Character'Val (10);
   begin
      Append (Result, "<!DOCTYPE html>" & LF & "<html>" & LF & "<head>" & LF & "<meta charset=""utf-8"">" & LF
              & "<title>" & Escaped_Bytes (Name) & "</title>" & LF
              & "</head>" & LF & "<body>" & LF);
      for B of Blocks loop
         case B.Kind is
            when Page_Break => Append (Result, "<hr>" & LF);
            when Title => Append (Result, "<h1 dir=""auto"">" & Escaped (B.Text) & "</h1>" & LF);
            when Heading => Append (Result, "<h2 dir=""auto"">" & Escaped (B.Text) & "</h2>" & LF);
            when Paragraph => Append (Result, "<p dir=""auto"">" & Escaped (B.Text) & "</p>" & LF);
         end case;
      end loop;
      Append (Result, "</body>" & LF & "</html>" & LF);
      return To_String (Result);
   end As_HTML;

   function As_RTF (Blocks : Block_Vectors.Vector) return String is
      Result : Unbounded_String;
      LF : constant Character := Character'Val (10);
      --  One UTF-16 unit as RTF's signed \u, with ? for readers without Unicode.
      procedure Unit (Code : Natural) is
      begin
         Append (Result, "\u" & Image (if Code >= 16#8000# then Code - 16#1_0000# else Code) & "?");
      end Unit;
      procedure Put_Text (Text : Wide_Wide_String) is
      begin
         for C of Text loop
            declare
               Code : constant Natural := Wide_Wide_Character'Pos (C);
            begin
               if C in '\' | '{' | '}' then
                  Append (Result, "\" & Character'Val (Code));
               elsif Code in 16#20# .. 16#7E# then
                  Append (Result, Character'Val (Code));
               elsif Code < 16#20# then
                  null;
               elsif Code <= 16#FFFF# then
                  Unit (Code);
               else
                  Unit (16#D800# + (Code - 16#1_0000#) / 16#400#);
                  Unit (16#DC00# + (Code - 16#1_0000#) mod 16#400#);
               end if;
            end;
         end loop;
      end Put_Text;
   begin
      Append (Result, "{\rtf1\ansi\ansicpg1252\uc1\deff0{\fonttbl{\f0\fswiss Helvetica;}}\f0\fs24" & LF);
      for B of Blocks loop
         if B.Kind = Page_Break then
            Append (Result, "\page" & LF);
         else
            Append (Result, "{\pard" & (if Right_To_Left (B.Text) then "\rtlpar" else "")
                    & (case B.Kind is when Title => "\b\fs40 ", when Heading => "\b\fs30 ", when others => " "));
            Put_Text (B.Text);
            Append (Result, "\par}" & LF);
         end if;
      end loop;
      Append (Result, "}" & LF);
      return To_String (Result);
   end As_RTF;

   function As_Word_XML (Blocks : Block_Vectors.Vector) return String is
      Result : Unbounded_String;
   begin
      Append (Result, "<?xml version=""1.0"" encoding=""UTF-8"" standalone=""yes""?>"
              & "<w:document xmlns:w=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><w:body>");
      for B of Blocks loop
         if B.Kind = Page_Break then
            Append (Result, "<w:p><w:r><w:br w:type=""page""/></w:r></w:p>");
         else
            declare
               RTL : constant Boolean := Right_To_Left (B.Text);
            begin
               Append (Result, "<w:p>" & (if RTL then "<w:pPr><w:bidi/></w:pPr>" else "") & "<w:r><w:rPr>"
                       & (case B.Kind is when Title => "<w:b/><w:sz w:val=""40""/>",
                                         when Heading => "<w:b/><w:sz w:val=""30""/>", when others => "")
                       & (if RTL then "<w:rtl/>" else "") & "</w:rPr><w:t xml:space=""preserve"">"
                       & Escaped (B.Text) & "</w:t></w:r></w:p>");
            end;
         end if;
      end loop;
      Append (Result, "<w:sectPr/></w:body></w:document>");
      return To_String (Result);
   end As_Word_XML;

   --  ZIP, for Word's package: each part Deflate compressed, names in UTF-8, the date 1 January 1980.

   type CRC_Table is array (Interfaces.Unsigned_32 range 0 .. 255) of Interfaces.Unsigned_32;

   function Make_Table return CRC_Table is
      T : CRC_Table;
   begin
      for N in T'Range loop
         declare
            C : Interfaces.Unsigned_32 := N;
         begin
            for K in 1 .. 8 loop
               C := (if (C and 1) /= 0 then 16#EDB8_8320# xor Interfaces.Shift_Right (C, 1)
                     else Interfaces.Shift_Right (C, 1));
            end loop;
            T (N) := C;
         end;
      end loop;
      return T;
   end Make_Table;

   Table : constant CRC_Table := Make_Table;

   function CRC_32 (Data : String) return Interfaces.Unsigned_32 is
      C : Interfaces.Unsigned_32 := 16#FFFF_FFFF#;
   begin
      for Ch of Data loop
         C := Table ((C xor Interfaces.Unsigned_32 (Character'Pos (Ch))) and 16#FF#) xor Interfaces.Shift_Right (C, 8);
      end loop;
      return C xor 16#FFFF_FFFF#;
   end CRC_32;

   function Le_16 (V : Natural) return String is
     ([Character'Val (V mod 256), Character'Val (V / 256 mod 256)]);

   function Le_32 (V : Interfaces.Unsigned_32) return String is
     ([Character'Val (Natural (V and 16#FF#)), Character'Val (Natural (Interfaces.Shift_Right (V, 8) and 16#FF#)),
       Character'Val (Natural (Interfaces.Shift_Right (V, 16) and 16#FF#)),
       Character'Val (Natural (Interfaces.Shift_Right (V, 24) and 16#FF#))]);

   function Le_N (V : Natural) return String is (Le_32 (Interfaces.Unsigned_32 (V)));

   function Deflated (Data : String; Ok : in out Boolean) return String is
      Input : Zlib.Byte_Array (0 .. Data'Length - 1);
      Status : Zlib.Status_Code;
   begin
      for I in Data'Range loop
         Input (I - Data'First) := Zlib.Byte (Character'Pos (Data (I)));
      end loop;
      declare
         Packed : constant Zlib.Byte_Array := Zlib.Deflate_Raw (Input, Zlib.Auto, Status);
         Result : String (1 .. Packed'Length);
      begin
         Ok := Ok and then Status = Zlib.Ok;
         for I in Result'Range loop
            Result (I) := Character'Val (Natural (Packed (Packed'First + I - 1)));
         end loop;
         return Result;
      end;
   end Deflated;

   type Part is record
      Name, Data : Unbounded_String;
   end record;
   type Part_Array is array (Positive range <>) of Part;

   function Zipped (Parts : Part_Array; Ok : in out Boolean) return String is
      Body_Part, Directory : Unbounded_String;
      Common_Flags : constant String := Le_16 (20) & Le_16 (16#0800#) & Le_16 (8) & Le_16 (0) & Le_16 (16#21#);
   begin
      for P of Parts loop
         declare
            Name : constant String := To_String (P.Name);
            Plain_Data : constant String := To_String (P.Data);
            Packed : constant String := Deflated (Plain_Data, Ok);
            Sizes : constant String :=
              Le_32 (CRC_32 (Plain_Data)) & Le_N (Packed'Length) & Le_N (Plain_Data'Length) & Le_16 (Name'Length);
            Offset : constant Natural := Length (Body_Part);
         begin
            Append (Body_Part, Le_N (16#0403_4B50#) & Common_Flags & Sizes & Le_16 (0) & Name & Packed);
            Append (Directory, Le_N (16#0201_4B50#) & Le_16 (20) & Common_Flags & Sizes & Le_16 (0) & Le_16 (0)
                    & Le_16 (0) & Le_16 (0) & Le_N (0) & Le_N (Offset) & Name);
         end;
      end loop;
      return To_String (Body_Part) & To_String (Directory) & Le_N (16#0605_4B50#) & Le_16 (0) & Le_16 (0)
        & Le_16 (Parts'Length) & Le_16 (Parts'Length) & Le_N (Length (Directory)) & Le_N (Length (Body_Part))
        & Le_16 (0);
   end Zipped;

   function As_DOCX (Blocks : Block_Vectors.Vector; Ok : in out Boolean) return String is
      Declaration : constant String := "<?xml version=""1.0"" encoding=""UTF-8"" standalone=""yes""?>";
      function P (Name, Data : String) return Part is (To_Unbounded_String (Name), To_Unbounded_String (Data));
   begin
      return Zipped
        ([P ("[Content_Types].xml", Declaration
             & "<Types xmlns=""http://schemas.openxmlformats.org/package/2006/content-types"">"
             & "<Default Extension=""rels"" ContentType=""application/vnd.openxmlformats-package.relationships+xml""/>"
             & "<Default Extension=""xml"" ContentType=""application/xml""/>"
             & "<Override PartName=""/word/document.xml"" ContentType=""application/"
             & "vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml""/></Types>"),
          P ("_rels/.rels", Declaration
             & "<Relationships xmlns=""http://schemas.openxmlformats.org/package/2006/relationships"">"
             & "<Relationship Id=""rId1"" Type=""http://schemas.openxmlformats.org/officeDocument/2006/"
             & "relationships/officeDocument"" Target=""word/document.xml""/></Relationships>"),
          P ("word/document.xml", As_Word_XML (Blocks))], Ok);
   end As_DOCX;

   function Written
     (Blocks : Block_Vectors.Vector; Format : Text_Format; Title : String; Ok : out Boolean) return String
   is
   begin
      Ok := True;
      case Format is
         when HTML => return As_HTML (Blocks, Title);
         when RTF => return As_RTF (Blocks);
         when DOCX => return As_DOCX (Blocks, Ok);
         when Plain =>
            Ok := False;
            return "";
      end case;
   end Written;

end Viewer_Document_Files;
