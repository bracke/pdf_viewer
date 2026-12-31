separate (Viewer_Document_Files)
--  An Excel workbook (ECMA-376 SpreadsheetML): a worksheet for each page, named "Page N", its cells inline strings
--  at their row and column, so the package needs no shared strings or styles.
function As_XLSX (Item : Document; Ok : in out Boolean) return String is
   Declaration : constant String := "<?xml version=""1.0"" encoding=""UTF-8"" standalone=""yes""?>";
   Main : constant String := "http://schemas.openxmlformats.org/spreadsheetml/2006/main";
   Relations : constant String := "http://schemas.openxmlformats.org/officeDocument/2006/relationships";
   All_Sheets : constant Sheet_Vectors.Vector := Sheets (Item);

   function P (Name, Data : String) return Part is (To_Unbounded_String (Name), To_Unbounded_String (Data));

   --  A column's letters: A to Z, then AA and on.
   function Letters (Column : Positive) return String is
     (if Column <= 26 then [Character'Val (Character'Pos ('A') + Column - 1)]
      else Letters ((Column - 1) / 26) & Character'Val (Character'Pos ('A') + (Column - 1) mod 26));

   --  A worksheet: its rows in order, each row's cells in order.
   function Sheet_XML (Cells : Cell_Vectors.Vector) return String is
      Result : Unbounded_String;
      Last_Row, Last_Column : Natural := 0;
   begin
      for C of Cells loop
         Last_Row := Natural'Max (Last_Row, C.Row);
         Last_Column := Natural'Max (Last_Column, C.Column);
      end loop;
      Append (Result, Declaration & "<worksheet xmlns=""" & Main & """><sheetData>");
      for Row in 1 .. Last_Row loop
         declare
            Line : Unbounded_String;
         begin
            for Column in 1 .. Last_Column loop
               for C of Cells loop
                  if C.Row = Row and then C.Column = Column then
                     Append (Line, "<c r=""" & Letters (Column) & Image (Row) & """ t=""inlineStr""><is>"
                             & "<t xml:space=""preserve"">" & Escaped (To_Wide_Wide_String (C.Text))
                             & "</t></is></c>");
                  end if;
               end loop;
            end loop;
            if Length (Line) > 0 then
               Append (Result, "<row r=""" & Image (Row) & """>" & To_String (Line) & "</row>");
            end if;
         end;
      end loop;
      Append (Result, "</sheetData></worksheet>");
      return To_String (Result);
   end Sheet_XML;

   function Workbook return String is
      Result : Unbounded_String;
   begin
      Append (Result, Declaration & "<workbook xmlns=""" & Main & """ xmlns:r=""" & Relations & """><sheets>");
      for S in 1 .. Natural (All_Sheets.Length) loop
         Append (Result, "<sheet name=""Page " & Image (S) & """ sheetId=""" & Image (S) & """ r:id=""rIdSheet"
                 & Image (S) & """/>");
      end loop;
      Append (Result, "</sheets></workbook>");
      return To_String (Result);
   end Workbook;

   function Workbook_Relationships return String is
      Result : Unbounded_String;
   begin
      Append (Result, Declaration
              & "<Relationships xmlns=""http://schemas.openxmlformats.org/package/2006/relationships"">");
      for S in 1 .. Natural (All_Sheets.Length) loop
         Append (Result, "<Relationship Id=""rIdSheet" & Image (S) & """ Type=""" & Relations
                 & "/worksheet"" Target=""worksheets/sheet" & Image (S) & ".xml""/>");
      end loop;
      Append (Result, "</Relationships>");
      return To_String (Result);
   end Workbook_Relationships;

   function Content_Types return String is
      Result : Unbounded_String;
   begin
      Append (Result, Declaration
              & "<Types xmlns=""http://schemas.openxmlformats.org/package/2006/content-types"">"
              & "<Default Extension=""rels"" ContentType=""application/vnd.openxmlformats-package.relationships+xml""/>"
              & "<Default Extension=""xml"" ContentType=""application/xml""/>"
              & "<Override PartName=""/xl/workbook.xml"" ContentType=""application/"
              & "vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml""/>");
      for S in 1 .. Natural (All_Sheets.Length) loop
         Append (Result, "<Override PartName=""/xl/worksheets/sheet" & Image (S) & ".xml"" ContentType=""application/"
                 & "vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml""/>");
      end loop;
      Append (Result, "</Types>");
      return To_String (Result);
   end Content_Types;

   Fixed : constant Part_Array :=
     [P ("[Content_Types].xml", Content_Types),
      P ("_rels/.rels", Declaration
         & "<Relationships xmlns=""http://schemas.openxmlformats.org/package/2006/relationships"">"
         & "<Relationship Id=""rId1"" Type=""" & Relations & "/officeDocument"" Target=""xl/workbook.xml""/>"
         & "</Relationships>"),
      P ("xl/workbook.xml", Workbook),
      P ("xl/_rels/workbook.xml.rels", Workbook_Relationships)];
   Worksheets : Part_Array (1 .. Natural (All_Sheets.Length));
begin
   for S in Worksheets'Range loop
      Worksheets (S) := P ("xl/worksheets/sheet" & Image (S) & ".xml", Sheet_XML (All_Sheets (S)));
   end loop;
   return Zipped (Fixed & Worksheets, Ok);
end As_XLSX;
