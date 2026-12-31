separate (Viewer_Document_Files)
function As_DOCX (Item : Document; Ok : in out Boolean) return String is
   Declaration : constant String := "<?xml version=""1.0"" encoding=""UTF-8"" standalone=""yes""?>";
   Text_Width : constant := 9_360;   --  twips across a page's text

   function P (Name, Data : String) return Part is (To_Unbounded_String (Name), To_Unbounded_String (Data));

   function EMU (Points : Long_Float) return String is
     (Image (Integer (Long_Float'Max (1.0, Long_Float'Min (2.0E9, Long_Float'Rounding (Points * 12_700.0))))));

   function Section (Columns : Positive) return String is
     ("<w:sectPr><w:type w:val=""nextPage""/><w:cols w:num=""" & Image (Columns) & """ w:space=""720""/>"
      & "</w:sectPr>");

   function Runs (Part : Block) return String is
      Result : Unbounded_String;
   begin
      for R in Part.First_Run .. Part.Last_Run loop
         declare
            Run : Text_Run renames Item.Runs (R);
            S : Run_Style renames Run.Style;
            Family : constant String := Family_Name (S);
            Size : constant String := Image (Half_Points (S));
         begin
            Append (Result, "<w:r><w:rPr><w:rFonts w:ascii=""" & Family & """ w:hAnsi=""" & Family & """ w:cs="""
                    & Family & """/>" & (if S.Bold then "<w:b/><w:bCs/>" else "")
                    & (if S.Italic then "<w:i/><w:iCs/>" else "")
                    & (if Is_Black (S) then "" else "<w:color w:val=""" & Colour_Hex (S) & """/>")
                    & "<w:sz w:val=""" & Size & """/><w:szCs w:val=""" & Size & """/>"
                    & (if Right_To_Left (Run.Text) then "<w:rtl/>" else "")
                    & "</w:rPr><w:t xml:space=""preserve"">" & Escaped (Run.Text) & "</w:t></w:r>");
         end;
      end loop;
      return To_String (Result);
   end Runs;

   function Paragraph (Part : Block) return String is
     ("<w:p>" & (if Right_To_Left (Text_Of (Item, Part)) then "<w:pPr><w:bidi/></w:pPr>" else "") & Runs (Part)
      & "</w:p>");

   function Drawing (Index : Positive) return String is
      Pic : Picture_Data renames Item.Pictures (Index);
      Id : constant String := Image (Index);
      CX : constant String := EMU (Pic.Width);
      CY : constant String := EMU (Pic.Height);
   begin
      return "<w:p><w:r><w:drawing><wp:inline distT=""0"" distB=""0"" distL=""0"" distR=""0"">"
        & "<wp:extent cx=""" & CX & """ cy=""" & CY & """/><wp:docPr id=""" & Id & """ name=""Picture " & Id
        & """/><a:graphic><a:graphicData uri=""http://schemas.openxmlformats.org/drawingml/2006/picture"">"
        & "<pic:pic><pic:nvPicPr><pic:cNvPr id=""" & Id & """ name=""image" & Id & ".png""/><pic:cNvPicPr/>"
        & "</pic:nvPicPr><pic:blipFill><a:blip r:embed=""rIdPicture" & Id & """/><a:stretch><a:fillRect/>"
        & "</a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x=""0"" y=""0""/><a:ext cx=""" & CX & """ cy="""
        & CY & """/></a:xfrm><a:prstGeom prst=""rect""><a:avLst/></a:prstGeom></pic:spPr></pic:pic>"
        & "</a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>";
   end Drawing;

   function Table_Head (Columns : Positive) return String is
      Border : constant String := " w:val=""single"" w:sz=""4"" w:space=""0"" w:color=""888888""/>";
      Result : Unbounded_String;
   begin
      Append (Result, "<w:tbl><w:tblPr><w:tblW w:w=""0"" w:type=""auto""/><w:tblBorders><w:top" & Border
              & "<w:left" & Border & "<w:bottom" & Border & "<w:right" & Border & "<w:insideH" & Border
              & "<w:insideV" & Border & "</w:tblBorders></w:tblPr><w:tblGrid>");
      for C in 1 .. Columns loop
         Append (Result, "<w:gridCol w:w=""" & Image (Text_Width / Columns) & """/>");
      end loop;
      Append (Result, "</w:tblGrid>");
      return To_String (Result);
   end Table_Head;

   function Body_XML return String is
      Result : Unbounded_String;
      Table_Columns : Positive := 1;
   begin
      Append (Result, Declaration & "<w:document"
              & " xmlns:w=""http://schemas.openxmlformats.org/wordprocessingml/2006/main"""
              & " xmlns:r=""http://schemas.openxmlformats.org/officeDocument/2006/relationships"""
              & " xmlns:wp=""http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"""
              & " xmlns:a=""http://schemas.openxmlformats.org/drawingml/2006/main"""
              & " xmlns:pic=""http://schemas.openxmlformats.org/drawingml/2006/picture""><w:body>");
      for I in 1 .. Natural (Item.Blocks.Length) loop
         declare
            Part : constant Block := Item.Blocks (I);
         begin
            case Part.Kind is
               when Page_Break =>
                  if Columns_Before (Item, I) = Columns_After (Item, I) then
                     Append (Result, "<w:p><w:r><w:br w:type=""page""/></w:r></w:p>");
                  else
                     --  The page's section ends here; the next page begins one of its own.
                     Append (Result, "<w:p><w:pPr>" & Section (Columns_Before (Item, I)) & "</w:pPr></w:p>");
                  end if;
               when Title | Heading | Paragraph =>
                  Append (Result, Paragraph (Part));
               when Table_Start =>
                  Table_Columns := Positive'Max (1, Part.Columns);
                  Append (Result, Table_Head (Table_Columns));
               when Table_Cell =>
                  Append (Result, (if Part.Column = 1 then "<w:tr>" else "") & "<w:tc><w:tcPr><w:tcW w:w="""
                          & Image (Text_Width / Table_Columns) & """ w:type=""dxa""/></w:tcPr>" & Paragraph (Part)
                          & "</w:tc>" & (if Part.Column = Table_Columns then "</w:tr>" else ""));
               when Table_End =>
                  Append (Result, "</w:tbl><w:p/>");
               when Picture =>
                  Append (Result, Drawing (Part.Image));
            end case;
         end;
      end loop;
      Append (Result, Section (if Item.Columns.Is_Empty then 1 else Item.Columns.Last_Element)
              & "</w:body></w:document>");
      return To_String (Result);
   end Body_XML;

   function Relationships return String is
      Result : Unbounded_String;
   begin
      Append (Result, Declaration
              & "<Relationships xmlns=""http://schemas.openxmlformats.org/package/2006/relationships"">");
      for I in 1 .. Natural (Item.Pictures.Length) loop
         Append (Result, "<Relationship Id=""rIdPicture" & Image (I) & """ Type=""http://schemas.openxmlformats.org/"
                 & "officeDocument/2006/relationships/image"" Target=""media/image" & Image (I) & ".png""/>");
      end loop;
      Append (Result, "</Relationships>");
      return To_String (Result);
   end Relationships;

   Fixed : constant Part_Array :=
     [P ("[Content_Types].xml", Declaration
         & "<Types xmlns=""http://schemas.openxmlformats.org/package/2006/content-types"">"
         & "<Default Extension=""rels"" ContentType=""application/vnd.openxmlformats-package.relationships+xml""/>"
         & "<Default Extension=""xml"" ContentType=""application/xml""/>"
         & "<Default Extension=""png"" ContentType=""image/png""/>"
         & "<Override PartName=""/word/document.xml"" ContentType=""application/"
         & "vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml""/></Types>"),
      P ("_rels/.rels", Declaration
         & "<Relationships xmlns=""http://schemas.openxmlformats.org/package/2006/relationships"">"
         & "<Relationship Id=""rId1"" Type=""http://schemas.openxmlformats.org/officeDocument/2006/"
         & "relationships/officeDocument"" Target=""word/document.xml""/></Relationships>"),
      P ("word/document.xml", Body_XML),
      P ("word/_rels/document.xml.rels", Relationships)];
   Media : Part_Array (1 .. Natural (Item.Pictures.Length));
begin
   for I in Media'Range loop
      Media (I) := (To_Unbounded_String ("word/media/image" & Image (I) & ".png"), Item.Pictures (I).PNG);
   end loop;
   return Zipped (Fixed & Media, Ok);
end As_DOCX;
