with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Strings.Fixed;
package body Fixture_PDFs is
   LF : constant Character := ASCII.LF;

   function Bytes (Data : String) return Pdflib.Byte_Array is
     ([for C of Data => Character'Pos (C)]);

   function Number (N : Natural) return String is (Ada.Strings.Fixed.Trim (N'Image, Ada.Strings.Left));

   type Objects is array (Positive range <>) of Unbounded_String;
   function U (S : String) return Unbounded_String renames To_Unbounded_String;

   function Stream (Attrs, Data : String) return Unbounded_String is
     (U ("<< " & Attrs & " /Length " & Number (Data'Length) & " >>" & LF & "stream" & LF & Data & LF & "endstream"));

   function Build (Items : Objects) return Pdflib.Byte_Array is
      Buffer : Unbounded_String := U ("%PDF-1.7" & LF);
      Count : constant String := Number (Items'Length + 1);
      Table : Unbounded_String := U ("xref" & LF & "0 " & Count & LF & "0000000000 65535 f " & LF);
   begin
      for I in Items'Range loop
         declare
            Offset : constant String := Number (Length (Buffer));
         begin
            Append (Table, String'(1 .. 10 - Offset'Length => '0') & Offset & " 00000 n " & LF);
            Append (Buffer, Number (I) & " 0 obj" & LF & To_String (Items (I)) & LF & "endobj" & LF);
         end;
      end loop;
      return Bytes (To_String (Buffer) & To_String (Table) & "trailer" & LF & "<< /Size " & Count
                    & " /Root 1 0 R >>" & LF & "startxref" & LF & Number (Length (Buffer)) & LF & "%%EOF" & LF);
   end Build;

   Root : constant Unbounded_String := U ("<< /Type /Catalog /Pages 2 0 R >>");
   Pages : constant Unbounded_String := U ("<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
   Page : constant String := "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ";

   function Basic return Pdflib.Byte_Array is
     (Build ([U ("<< /Type /Catalog /Pages 2 0 R /Outlines 6 0 R /AcroForm << /Fields [9 0 R]"
                 & " /DR << /Font << /Helv 5 0 R >> >> /DA (/Helv 12 Tf 0 g) >> >>"),
              Pages, U (Page & "200 160] /Resources << /Font << /Helv 5 0 R >> >>"
                        & " /Contents 4 0 R /Annots [8 0 R 9 0 R] >>"),
              Stream ("", "BT /Helv 16 Tf 10 120 Td (Reader) Tj ET"),
              U ("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"),
              U ("<< /Type /Outlines /First 7 0 R /Last 7 0 R /Count 1 >>"),
              U ("<< /Title (Start) /Parent 6 0 R /Dest [3 0 R /Fit] >>"),
              U ("<< /Type /Annot /Subtype /Link /Rect [10 115 70 138] /Dest [3 0 R /Fit] >>"),
              U ("<< /Type /Annot /Subtype /Widget /FT /Tx /Rect [10 20 130 50] /T (Name) /V (Ada) /P 3 0 R >>")]));

   function Navigation_Sample return Pdflib.Byte_Array is
     (Build ([U ("<< /Type /Catalog /Pages 2 0 R /Outlines 5 0 R /Dests << /there [4 0 R /Fit] >>"
                 & " /PageLabels << /Nums [0 << /P (same) >> 1 << /P (same) >>] >>"
                 & " /OpenAction << /S /JavaScript /JS (ignored) >> /AcroForm << /Fields [10 0 R] >> >>"),
              U ("<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>"),
              U (Page & "200 160] /Annots [8 0 R 9 0 R 10 0 R 11 0 R 12 0 R 13 0 R 14 0 R] >>"),
              U (Page & "200 160] >>"),
              U ("<< /Type /Outlines /First 6 0 R /Last 6 0 R /Count 2 >>"),
              U ("<< /Title (Parent) /Parent 5 0 R /First 7 0 R /Last 7 0 R /Count 1 /Dest [3 0 R /Fit] >>"),
              U ("<< /Title (Child) /Parent 6 0 R /Dest /there >>"),
              U ("<< /Subtype /Link /Rect [1 2 30 40] /A << /S /URI /URI (file:///etc/passwd) >> >>"),
              U ("<< /Subtype /Link /Rect [1 50 30 80] /A << /S /URI /URI (https://example.org/) >> >>"),
              U ("<< /Subtype /Widget /FT /Tx /Rect [40 10 80 30] /T (Account) /V (secret) /Ff 8192 /P 3 0 R >>"),
              U ("<< /Subtype /Link /Rect [45 60 55 70] /Dest [3 0 R /FitH 50] >>"),
              U ("<< /Subtype /Link /Rect [60 60 70 70] /Dest [3 0 R /XYZ 12 120 1.25] >>"),
              U ("<< /Subtype /Link /Rect [75 60 85 70] /Dest [3 0 R /XYZ null 120 null] >>"),
              U ("<< /Subtype /Link /Rect [90 60 99 70] /Dest [3 0 R /FitV 30] >>")]));

   function Repeated return Pdflib.Byte_Array is
     (Build ([Root, Pages, U (Page & "200 160] /Resources << /Font << /F 5 0 R >> >> /Contents 4 0 R >>"),
              Stream ("", "BT /F 1 Tf 3 Tr 0 10 Td (" & String'(1 .. 1005 => 'x') & ") Tj ET"),
              U ("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")]));

   function Text_Pages return Pdflib.Byte_Array is
      Resources : constant String := "200 160] /Resources << /Font << /F 7 0 R >> >> ";
   begin
      return Build
        ([Root, U ("<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>"),
          U (Page & Resources & "/Contents 5 0 R >>"), U (Page & Resources & "/Rotate 90 /Contents 6 0 R >>"),
          Stream ("", "BT /F 12 Tf 12 140 Td (Reader Reader) Tj 0 -18 Td (Stra\337e) Tj 0 -18 Td (caf\351) Tj"
                  & " 0 -18 Td 3 Tr (invisible) Tj ET"),
          Stream ("", "BT /F 12 Tf 0 1 -1 0 45 12 Tm (Second) Tj ET"),
          U ("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>")]);
   end Text_Pages;

   function Layout return Pdflib.Byte_Array is
   begin
      return Build
        ([Root, Pages, U (Page & "300 300] /Resources << /Font << /F 5 0 R >> >> /Contents 4 0 R >>"),
          Stream ("", "BT /F 24 Tf 20 260 Td (Results) Tj ET BT /F 12 Tf 20 225 Td (The first part) Tj"
                  & " 0 -14 Td (is contin-) Tj 0 -14 Td (ued here) Tj 0 -40 Td (Another part) Tj ET"),
          U ("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>")]);
   end Layout;

   function Rich_Layout return Pdflib.Byte_Array is
      Columns : Unbounded_String;
   begin
      for I in 1 .. 4 loop
         Append (Columns, "BT /F 12 Tf 20 " & Number (270 - 14 * I) & " Td (Left column line " & Number (I)
                 & " text) Tj ET BT /F 12 Tf 170 " & Number (270 - 14 * I) & " Td (Right column line "
                 & Number (I) & " text) Tj ET ");
      end loop;
      return Build
        ([Root, U ("<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>"),
          U (Page & "300 300] /Resources << /Font << /F 7 0 R /B 8 0 R /I 9 0 R >> /XObject << /Im 10 0 R >> >>"
             & " /Contents 5 0 R >>"),
          U (Page & "320 300] /Resources << /Font << /F 7 0 R >> >> /Contents 6 0 R >>"),
          Stream ("", "1 0 0 rg BT /B 20 Tf 20 270 Td (Report) Tj ET 0 g BT /I 12 Tf 20 245 Td (In brief) Tj ET"
                  & " BT /F 12 Tf 20 220 Td (Name) Tj 130 0 Td (Age) Tj ET"
                  & " BT /F 12 Tf 20 204 Td (Ann) Tj 130 0 Td (31) Tj ET"
                  & " BT /F 12 Tf 20 188 Td (Bob) Tj 130 0 Td (45) Tj ET"
                  & " q 60 0 0 40 20 130 cm /Im Do Q BT /F 12 Tf 20 100 Td (After the picture) Tj ET"),
          Stream ("", To_String (Columns)),
          U ("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>"),
          U ("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>"),
          U ("<< /Type /Font /Subtype /Type1 /BaseFont /Times-Italic /Encoding /WinAnsiEncoding >>"),
          Stream ("/Type /XObject /Subtype /Image /Width 2 /Height 2 /ColorSpace /DeviceGray /BitsPerComponent 8",
                  [Character'Val (64), Character'Val (128), Character'Val (128), Character'Val (64)])]);
   end Rich_Layout;

   function Layered return Pdflib.Byte_Array is
      function Line (Tag, Words : String; Y : Natural) return String is
        ("/OC /" & Tag & " BDC BT /F 12 Tf 20 " & Number (Y) & " Td (" & Words & ") Tj ET EMC ");
   begin
      return Build
        ([U ("<< /Type /Catalog /Pages 2 0 R /OCProperties << /OCGs [5 0 R 6 0 R 7 0 R 8 0 R] /D << /OFF [6 0 R"
             & " 8 0 R] /Locked [7 0 R] /RBGroups [[6 0 R 8 0 R]] /Order [5 0 R 6 0 R 7 0 R 8 0 R] >> >> >>"),
          U ("<< /Type /Pages /Kids [3 0 R] /Count 1 >>"),
          U (Page & "300 300] /Resources << /Font << /F 9 0 R >> /Properties << /A 5 0 R /B 6 0 R /C 7 0 R"
             & " /D 8 0 R >> >> /Contents 4 0 R >>"),
          Stream ("", Line ("A", "Alpha words", 250) & Line ("B", "Beta words", 220) & Line ("C", "Gamma words", 190)
                  & Line ("D", "Delta words", 160)),
          U ("<< /Type /OCG /Name (Alpha) >>"), U ("<< /Type /OCG /Name (Beta) >>"),
          U ("<< /Type /OCG /Name (Gamma) >>"), U ("<< /Type /OCG /Name (Delta) >>"),
          U ("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>")]);
   end Layered;

   function Scripts return Pdflib.Byte_Array is
      function Map (Ranges, Pairs : String) return Unbounded_String is
        (Stream ("", "begincmap /CMapName /Viewer def 1 begincodespacerange " & Ranges
                 & " endcodespacerange " & Pairs & " endcmap"));
   begin
      return Build
        ([Root, Pages, U (Page & "200 160] /Resources << /Font << /H 5 0 R /V 7 0 R >> >> /Contents 4 0 R >>"),
          Stream ("", "BT /H 12 Tf 3 Tr 12 140 Td (CBA) Tj 0 -18 Td (D) Tj ET"
                  & " BT /V 10 Tf 3 Tr 140 80 Td <00010002> Tj ET"),
          U ("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding /ToUnicode 6 0 R >>"),
          Map ("<00> <FF>", "1 beginbfrange <41> <43> <05D0> endbfrange 1 beginbfchar <44> <FB03> endbfchar"),
          U ("<< /Type /Font /Subtype /Type0 /BaseFont /Viewer /Encoding /Identity-V"
             & " /DescendantFonts [8 0 R] /ToUnicode 9 0 R >>"),
          U ("<< /Type /Font /Subtype /CIDFontType0 /BaseFont /Viewer /CIDSystemInfo"
             & " << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> /DW 1000 >>"),
          Map ("<0000> <FFFF>", "2 beginbfchar <0001> <4E00> <0002> <4E8C> endbfchar")]);
   end Scripts;

   function Fixed return Pdflib.Byte_Array is
     (Build ([Root, Pages, U (Page & "100 100] /Rotate 90 /Annots [4 0 R] >>"),
              U ("<< /Type /Annot /Subtype /Square /Rect [10 10 30 20] /F 28 /AP << /N 5 0 R >> >>"),
              Stream ("/Type /XObject /Subtype /Form /BBox [0 0 10 10]", "1 0 0 rg 0 0 10 10 re f")]));

   function Mixed return Pdflib.Byte_Array is
      Items : Objects (1 .. 6);
   begin
      Items (1) := Root;
      Items (2) := U ("<< /Type /Pages /Kids [3 0 R 4 0 R 5 0 R 6 0 R] /Count 4 >>");
      for I in 0 .. 3 loop
         Items (I + 3) := U ("<< /Type /Page /Parent 2 0 R /MediaBox [-100 -200 600 700]"
                             & " /CropBox [-50 -20 150 280] /UserUnit 2 /Rotate " & Number (I * 90) & " >>");
      end loop;
      return Build (Items);
   end Mixed;

   function Blank_Pages (Count : Positive) return Pdflib.Byte_Array is
      Items : Objects (1 .. Count + 2);
      Kids : Unbounded_String;
   begin
      for I in 1 .. Count loop
         Append (Kids, Number (I + 2) & " 0 R ");
         Items (I + 2) := U ("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 160] >>");
      end loop;
      Items (1) := Root;
      Items (2) := U ("<< /Type /Pages /Kids [" & To_String (Kids) & "] /Count " & Number (Count) & " >>");
      return Build (Items);
   end Blank_Pages;

   function Masked (Data : String) return Pdflib.Byte_Array is
     (Build ([Root, Pages, U (Page & "60 42] /Resources << /XObject << /Im 5 0 R >> >> /Contents 4 0 R >>"),
              Stream ("", "q 60 0 0 42 0 0 cm /Im Do Q"),
              Stream ("/Type /XObject /Subtype /Image /Width 60 /Height 42 /Filter /JPXDecode /SMask 6 0 R", Data),
              Stream ("/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceGray /BitsPerComponent 8",
                      [1 => Character'Val (255)])]));

   function Scan (Data : String; JPX : Boolean) return Pdflib.Byte_Array is
      W : constant String := (if JPX then "60" else "44");
      H : constant String := (if JPX then "42" else "27");
   begin
      return Build ([Root, Pages, U (Page & W & " " & H & "] /Resources << /XObject << /Im 5 0 R >> >>"
                                     & " /Contents 4 0 R >>"),
                     Stream ("", "q " & W & " 0 0 " & H & " 0 0 cm /Im Do Q"),
                     Stream ("/Type /XObject /Subtype /Image /Width " & W & " /Height " & H
                             & (if JPX then " /Filter /JPXDecode"
                                else " /ColorSpace /DeviceGray /BitsPerComponent 1 /Filter /JBIG2Decode"), Data)]);
   end Scan;
end Fixture_PDFs;
