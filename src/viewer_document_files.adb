with Ada.Characters.Handling;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Ada.Strings.Wide_Wide_Unbounded;
with Interfaces;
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
      or else Ending (Path) = "rtf" or else Ending (Path) = "docx" or else Ending (Path) = "csv"
      or else Ending (Path) = "xlsx");

   function Format_Of (Path : String) return Text_Format is
     (if Ending (Path) = "txt" then Plain elsif Ending (Path) in "html" | "htm" then HTML
      elsif Ending (Path) = "rtf" then RTF elsif Ending (Path) = "csv" then CSV
      elsif Ending (Path) = "xlsx" then XLSX else DOCX);

   function Is_Space (C : Wide_Wide_Character) return Boolean is
     (C in ' ' | Wide_Wide_Character'Val (9) | Wide_Wide_Character'Val (10) | Wide_Wide_Character'Val (13)
      | Wide_Wide_Character'Val (16#A0#));

   procedure Add_Page
     (List : Pdflib.Display_Lists.Display_List; Data : Pdflib.Text.Extracted_Text;
      Pictures : Picture_Vectors.Vector; Item : in out Document) is separate;

   procedure Add_Empty_Page (Item : in out Document) is
   begin
      if not Item.Columns.Is_Empty then
         Item.Blocks.Append (Block'(Kind => Page_Break, others => <>));
      end if;
      Item.Columns.Append (1);
   end Add_Empty_Page;

   function Text_Of (Item : Document; Part : Block) return Wide_Wide_String is
      Result : Unbounded_Wide_Wide_String;
   begin
      for R in Part.First_Run .. Part.Last_Run loop
         Append (Result, Item.Runs (R).Text);
      end loop;
      return To_Wide_Wide_String (Result);
   end Text_Of;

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

   --  Two hexadecimal digits of a byte value.
   function Hex (V : Natural) return String is
      Digits_Of : constant String := "0123456789ABCDEF";
   begin
      return [Digits_Of (V / 16 + 1), Digits_Of (V mod 16 + 1)];
   end Hex;

   --  A style's colour as six hexadecimal digits.
   function Colour_Hex (S : Run_Style) return String is (Hex (S.Red) & Hex (S.Green) & Hex (S.Blue));

   function Is_Black (S : Run_Style) return Boolean is (S.Red = 0 and then S.Green = 0 and then S.Blue = 0);

   --  The family to name: the font's own, else one of its kind every system has.
   function Family_Name (S : Run_Style) return String is
     (if S.Family_Last > 0 then S.Family (1 .. S.Family_Last)
      else (case S.Kind is when Sans => "Arial", when Serif => "Times New Roman", when Mono => "Courier New"));

   --  A size in half points, as RTF and Word count them.
   function Half_Points (S : Run_Style) return Natural is
     (Natural (Long_Float'Max (2.0, Long_Float'Min (1_600.0, Long_Float'Rounding (S.Size * 2.0)))));

   --  A length in points as twentieths of a point (twips).
   function Twips (Points : Long_Float) return Natural is
     (Natural (Long_Float'Max (1.0, Long_Float'Min (1.0E8, Long_Float'Rounding (Points * 20.0)))));

   --  The columns of the page block Index is on (with Columns_After, of the page after the break at Index).
   function Columns_Before (Item : Document; Index : Positive) return Positive is
      Page : Positive := 1;
   begin
      for I in 1 .. Index - 1 loop
         if Item.Blocks (I).Kind = Page_Break then
            Page := Page + 1;
         end if;
      end loop;
      return (if Page <= Natural (Item.Columns.Length) then Item.Columns (Page) else 1);
   end Columns_Before;

   function Columns_After (Item : Document; Index : Positive) return Positive is
     (Columns_Before (Item, Index + 1));

   --  The bytes of a string as Base64, for pictures inside a web page.
   function Base64 (Data : String) return String is
      Alphabet : constant String := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
      Result : Unbounded_String;
      I : Natural := Data'First;
   begin
      while I <= Data'Last loop
         declare
            Count : constant Positive := Natural'Min (3, Data'Last - I + 1);
            B : array (1 .. 3) of Natural := [others => 0];
            Bits : Natural;
         begin
            for K in 1 .. Count loop
               B (K) := Character'Pos (Data (I + K - 1));
            end loop;
            Bits := B (1) * 65_536 + B (2) * 256 + B (3);
            Append (Result, Alphabet (Bits / 262_144 + 1));
            Append (Result, Alphabet (Bits / 4_096 mod 64 + 1));
            Append (Result, (if Count >= 2 then Alphabet (Bits / 64 mod 64 + 1) else '='));
            Append (Result, (if Count = 3 then Alphabet (Bits mod 64 + 1) else '='));
            I := I + Count;
         end;
      end loop;
      return To_String (Result);
   end Base64;

   function As_HTML (Item : Document; Name : String) return String is separate;

   function As_RTF (Item : Document) return String is separate;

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

   function As_DOCX (Item : Document; Ok : in out Boolean) return String is separate;

   --  Spreadsheets.

   --  A cell of a sheet: its row and column from 1, and its text.
   type Cell is record
      Row, Column : Positive := 1;
      Text : Unbounded_Wide_Wide_String;
   end record;
   package Cell_Vectors is new Ada.Containers.Vectors (Positive, Cell);
   package Sheet_Vectors is new Ada.Containers.Vectors (Positive, Cell_Vectors.Vector, Cell_Vectors."=");

   --  The document's cells, a sheet for each page: a table's cells where they stand, below the rows before it; each
   --  heading and paragraph a row of one cell. Pictures are left out.
   function Sheets (Item : Document) return Sheet_Vectors.Vector is
      Result : Sheet_Vectors.Vector;
      Current : Cell_Vectors.Vector;
      Next_Row : Positive := 1;   --  the first row not used yet
      Table_Row : Positive := 1;  --  the row a table's first row goes in
      Table_Rows : Natural := 0;
   begin
      for Part of Item.Blocks loop
         case Part.Kind is
            when Paragraph | Heading | Title =>
               if Part.Last_Run >= Part.First_Run then
                  Current.Append (Cell'(Next_Row, 1, To_Unbounded_Wide_Wide_String (Text_Of (Item, Part))));
                  Next_Row := Next_Row + 1;
               end if;
            when Page_Break =>
               Result.Append (Current);
               Current.Clear;
               Next_Row := 1;
            when Table_Start =>
               Table_Row := Next_Row;
               Table_Rows := Part.Rows;
            when Table_Cell =>
               Current.Append (Cell'(Table_Row + Part.Row - 1, Part.Column,
                                To_Unbounded_Wide_Wide_String (Text_Of (Item, Part))));
            when Table_End =>
               Next_Row := Table_Row + Table_Rows;
            when Picture =>
               null;
         end case;
      end loop;
      Result.Append (Current);
      return Result;
   end Sheets;

   --  A CSV field: quoted when it holds a comma, a quote or a line break, its quotes doubled (RFC 4180).
   function CSV_Field (Text : Wide_Wide_String) return String is
      Plain_Text : constant String := UTF_8 (Text);
      Quoted : Unbounded_String;
      Needs : Boolean := False;
   begin
      for C of Plain_Text loop
         if C = '"' then
            Append (Quoted, """""");
            Needs := True;
         else
            Append (Quoted, C);
            Needs := Needs or else C in ',' | Character'Val (10) | Character'Val (13);
         end if;
      end loop;
      return (if Needs then '"' & To_String (Quoted) & '"' else Plain_Text);
   end CSV_Field;

   --  Every page's rows, cells apart by commas, lines ended by CR LF, an empty line between pages.
   function As_CSV (Item : Document) return String is
      Line_End : constant String := [Character'Val (13), Character'Val (10)];
      Result : Unbounded_String;
      All_Sheets : constant Sheet_Vectors.Vector := Sheets (Item);
   begin
      for S in All_Sheets.First_Index .. All_Sheets.Last_Index loop
         if S > All_Sheets.First_Index then
            Append (Result, Line_End);
         end if;
         declare
            Cells : Cell_Vectors.Vector renames All_Sheets (S);
            Last_Row : Natural := 0;
         begin
            for C of Cells loop
               Last_Row := Natural'Max (Last_Row, C.Row);
            end loop;
            for Row in 1 .. Last_Row loop
               declare
                  Width : Natural := 0;
               begin
                  for C of Cells loop
                     if C.Row = Row then
                        Width := Natural'Max (Width, C.Column);
                     end if;
                  end loop;
                  for Column in 1 .. Width loop
                     if Column > 1 then
                        Append (Result, ",");
                     end if;
                     for C of Cells loop
                        if C.Row = Row and then C.Column = Column then
                           Append (Result, CSV_Field (To_Wide_Wide_String (C.Text)));
                        end if;
                     end loop;
                  end loop;
                  Append (Result, Line_End);
               end;
            end loop;
         end;
      end loop;
      return To_String (Result);
   end As_CSV;

   function As_XLSX (Item : Document; Ok : in out Boolean) return String is separate;

   function Written (Item : Document; Format : Text_Format; Title : String; Ok : out Boolean) return String is
   begin
      Ok := True;
      case Format is
         when HTML => return As_HTML (Item, Title);
         when RTF => return As_RTF (Item);
         when DOCX => return As_DOCX (Item, Ok);
         when CSV => return As_CSV (Item);
         when XLSX => return As_XLSX (Item, Ok);
         when Plain =>
            Ok := False;
            return "";
      end case;
   end Written;

end Viewer_Document_Files;
