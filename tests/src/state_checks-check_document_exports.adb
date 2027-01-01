with Ada.Streams;
with Pdflib.Page_Copies.Redactions;
with Imagelib;
with Viewer_Exchange;
with Viewer_Flattenings;
with Viewer_Page_Files;
with Pdflib.Optional_Content;
with Pdflib.Display_Lists;
with Pdflib.Rendering;
with Viewer_Redactions;
with Zlib;
with Ada.Streams.Stream_IO;
with Fixture_PDFs;
separate (State_Checks)
--  A whole document exported: every page as a PNG image of its own, and the text of every page in one file, a form
--  feed between pages. The comments a document already has go into an exported comments file too, as the tab
--  changed them (pdflib D63).
procedure Check_Document_Exports is
   Two : constant String := Temp & "/two.pdf";
   Picture : constant String := Temp & "/every.png";
   Text_Path : constant String := Temp & "/text.txt";
   Annotated : constant String := Temp & "/annotated.pdf";
   XFDF_Path : constant String := Temp & "/own.xfdf";
   PNG_Signature : constant String := Character'Val (16#89#) & "PNG";
   Marked : Snapshot := Inspect (Original);
   Pages : Pdflib.Page_Copies.Choice_Vectors.Vector;
   Found : Marks.Vector;
   Skipped : Natural;

   Line : Point_Lists.Vector;
   function Contents (Path : String) return String is
   begin
      return To_String (F.Read (Path, 16 * 1_048_576));
   exception
      when F.File_Error =>  --  AQ: audited exception boundary. Name the file a check could not read.
         Assert (False, "could not read " & Path);
         return "";
   end Contents;
   function Count (Text : String; Part : String) return Natural is (Ada.Strings.Fixed.Count (Text, Part));

   --  Path as Kind, decoded; Label names it in failures.
   function Decoded (Path : String; Kind : Imagelib.Format; Label : String) return Imagelib.Image is
      Data : constant String := Contents (Path);
      Bytes : Imagelib.Byte_Array (1 .. Ada.Streams.Stream_Element_Offset (Data'Length));
      Picture : Imagelib.Image;
      Status : Imagelib.Outcome;
      use type Imagelib.Format;
      use type Imagelib.Outcome;
   begin
      for I in Data'Range loop
         Bytes (Ada.Streams.Stream_Element_Offset (I - Data'First + 1)) := Character'Pos (Data (I));
      end loop;
      Assert (Imagelib.Detect (Bytes) = Kind, Label & " is " & Kind'Image & ": " & Imagelib.Detect (Bytes)'Image);
      Imagelib.Decode_File (Path, Picture, Status);
      Assert (Status = Imagelib.Decoded, Label & " decodes: " & Status'Image);
      return Picture;
   end Decoded;

   --  The largest difference of a colour value between two pictures of one size, and how many values differ by
   --  more than 48.
   procedure Compare (A, B : Imagelib.Image; Largest, Far : out Natural) is
   begin
      Largest := 0;
      Far := 0;
      for P in 0 .. A.Width * A.Height - 1 loop
         for K in 0 .. 2 loop
            declare
               Gap : constant Natural :=
                 abs (Integer (A.Pixels.Element (4 * P + K)) - Integer (B.Pixels.Element (4 * P + K)));
            begin
               Largest := Natural'Max (Largest, Gap);
               Far := Far + (if Gap > 48 then 1 else 0);
            end;
         end loop;
      end loop;
   end Compare;

   --  How many pixels of a picture are black or nearly.
   function Dark (Picture : Imagelib.Image) return Natural is
      Count : Natural := 0;
   begin
      for P in 0 .. Picture.Width * Picture.Height - 1 loop
         Count := Count + (if Natural (Picture.Pixels.Element (4 * P)) < 64 then 1 else 0);
      end loop;
      return Count;
   end Dark;
begin
   --  A document of two pages: the fixture's one page and a blank page.
   Pages.Append (Pdflib.Page_Copies.Page_Choice'(Page => 1, others => <>));
   Pages.Append (Pdflib.Page_Copies.Page_Choice'(Blank => True, others => <>));
   declare
      Written : constant Outcome := Viewer_Page_Copies.Save (Store, Marked, Original, "", Two, Pages, True);
   begin
      Assert (Written = Ready, "two pages written: " & Written'Image);
   end;
   declare
      Doubled : constant Snapshot := Inspect (Two);
      First : constant String := Viewer_Page_Copies.Part_Path (Picture, 1);
      Second : constant String := Viewer_Page_Copies.Part_Path (Picture, 2);
   begin
      Assert (First = Temp & "/every-1.png", "page files named as split parts: " & First);
      --  Every page as an image.
      Assert (Viewer_Page_Files.Save_Pages (Store, Doubled, Two, Picture, False, False) = Refused,
              "images refused without the copy permission");
      Assert (not D.Exists (First), "nothing written then");
      declare
         Written : constant Outcome := Viewer_Page_Files.Save_Pages (Store, Doubled, Two, Picture, False, True);
      begin
         Assert (Written = Ready, "every page as PNG: " & Written'Image & D.Exists (First)'Image
                 & D.Exists (Second)'Image);
      end;
      Assert (D.Exists (First) and then D.Exists (Second) and then not D.Exists (Picture)
              and then not D.Exists (Viewer_Page_Copies.Part_Path (Picture, 3)), "one file per page");
      Assert (Contents (First)'Length > 8 and then Contents (First) (1 .. 4) = PNG_Signature
              and then Contents (Second) (1 .. 4) = PNG_Signature, "both are PNG images");
      D.Delete_File (First);
      Assert (Viewer_Page_Files.Save_Pages (Store, Doubled, Two, Picture, False, True) = Exists
              and then not D.Exists (First), "a taken page file stops the export before anything is written");
      Assert (Viewer_Page_Files.Save_Pages (Store, Doubled, Two, Picture, True, True) = Ready
              and then D.Exists (First), "replaced when approved");
      Assert (Viewer_Page_Files.Save_Pages (Store, Doubled, Two, Temp & "/every.txt", True, True) = Refused,
              "an ending of no image refused");
      --  JPEG and TIFF, by the path's ending, at the resolution chosen, of a page with a black box.
      declare
         Doc : Pdflib.Documents.Document;
         Log : Pdflib.Diagnostics.Diagnostic_List;
         Size : Pdflib.Pages.Page_Descriptor;
         Code : Pdflib.Status;
         Boxed : constant String := Temp & "/boxed.pdf";
         Areas : Pdflib.Page_Copies.Redactions.Area_Vectors.Vector;
         PNG_Path : constant String := Temp & "/boxed.png";
         JPEG_Path : constant String := Temp & "/every.JPG";
         TIFF_Path : constant String := Temp & "/boxed.tiff";
         Largest, Far : Natural;
      begin
         Areas.Append (Pdflib.Page_Copies.Redactions.Area'(Page => 1, Box => ((10.0, 10.0), (60.0, 60.0))));
         Assert (Viewer_Redactions.Save (Store, Doubled, Two, Boxed, Root & "share/fonts/urw-base35", Areas, False)
                 = Ready, "a page with a black box");
         Pdflib.Documents.Open_File (Doc, Boxed, Pdflib.Limits.Default_Profile, Code, Repair => False);
         Pdflib.Pages.Get (Doc, 1, Size, Log, Code);
         Assert (Code = Pdflib.Success, "page size of the boxed page");
         declare
            Value : constant Snapshot := Inspect (Boxed);
            As_PNG : constant Outcome :=
              Viewer_Page_Files.Save_Page (Store, Value, Boxed, PNG_Path, 1, False, True, DPI => 300);
            As_TIFF : constant Outcome :=
              Viewer_Page_Files.Save_Page (Store, Value, Boxed, TIFF_Path, 1, False, True, DPI => 300);
            As_JPEG : constant Outcome :=
              Viewer_Page_Files.Save_Pages (Store, Value, Boxed, JPEG_Path, False, True, DPI => 300);
         begin
            Assert (As_PNG = Ready and then As_TIFF = Ready and then As_JPEG = Ready,
                    "the page as PNG, TIFF and JPEG: " & As_PNG'Image & " " & As_TIFF'Image & " " & As_JPEG'Image);
         end;
         declare
            Reference : constant Imagelib.Image := Decoded (PNG_Path, Imagelib.PNG, "PNG page");
            TIFF_Image : constant Imagelib.Image := Decoded (TIFF_Path, Imagelib.TIFF, "TIFF page");
            JPEG_Image : constant Imagelib.Image :=
              Decoded (Viewer_Page_Copies.Part_Path (JPEG_Path, 1), Imagelib.JPEG, "JPEG page");
         begin
            Assert (abs (Long_Float (Reference.Width) - Size.Width * 300.0 / 72.0) <= 2.0,
                    "the page at 300 dpi:" & Reference.Width'Image);
            Assert (Dark (Reference) > 50 * 50, "the black box drawn:" & Dark (Reference)'Image);
            Assert (TIFF_Image.Width = Reference.Width and then TIFF_Image.Height = Reference.Height
                    and then JPEG_Image.Width = Reference.Width and then JPEG_Image.Height = Reference.Height,
                    "all three of one size");
            Compare (Reference, TIFF_Image, Largest, Far);
            Assert (Largest = 0, "the TIFF holds the page's pixels exactly:" & Largest'Image);
            Compare (Reference, JPEG_Image, Largest, Far);
            Assert (Far * 1000 < Reference.Width * Reference.Height * 3,
                    "the JPEG close to the page:" & Far'Image & Largest'Image);
         end;
         Assert (Character'Pos (Contents (TIFF_Path) (1)) = Character'Pos ('I'), "a little-endian TIFF");
         Assert (Viewer_Page_Files.Save_Page (Store, Doubled, Two, Temp & "/low.tif", 1, False, True, DPI => 72)
                 = Ready and then Decoded (Temp & "/low.tif", Imagelib.TIFF, "72 dpi TIFF").Width
                                  = Natural (Long_Float'Rounding (Size.Width)), "a page at 72 dpi");
         D.Delete_File (PNG_Path);
         D.Delete_File (TIFF_Path);
         D.Delete_File (Viewer_Page_Copies.Part_Path (JPEG_Path, 1));
         D.Delete_File (Viewer_Page_Copies.Part_Path (JPEG_Path, 2));
         D.Delete_File (Temp & "/low.tif");
         --  Windows deletes no file that is still open.
         Pdflib.Documents.Close (Doc);
         D.Delete_File (Boxed);
      end;
      --  Text in a base font the document does not embed, drawn from the bundled standard fonts.
      declare
         Reader : constant String := Temp & "/reader.png";
      begin
         Assert (Viewer_Page_Files.Save_Page (Store, Marked, Original, Reader, 1, False, True) = Ready,
                 "the sample page as an image");
         Assert (Dark (Decoded (Reader, Imagelib.PNG, "sample page")) > 20,
                 "its Helvetica text drawn:" & Dark (Decoded (Reader, Imagelib.PNG, "sample page"))'Image);
         D.Delete_File (Reader);
      end;
      --  The text of every page.
      Assert (Viewer_Page_Files.Save_Text (Store, Doubled, Two, Text_Path, False, False) = Refused,
              "text refused without the copy permission");
      Assert (Viewer_Page_Files.Save_Text (Store, Doubled, Two, Text_Path, False, True) = Ready, "the text");
      declare
         Text : constant String := Contents (Text_Path);
      begin
         Assert (Count (Text, "Reader") = 1 and then Count (Text, [1 => Character'Val (12)]) = 1
                 and then Ada.Strings.Fixed.Index (Text, "Reader")
                          < Ada.Strings.Fixed.Index (Text, [1 => Character'Val (12)]),
                 "the first page's text, a form feed, the blank page: " & Text);
      end;
      Assert (Viewer_Page_Files.Save_Text (Store, Doubled, Two, Text_Path, False, True) = Exists,
              "an existing text file kept without approval");
      Assert (Viewer_Page_Files.Save_Text (Store, Doubled, Two, Two, True, True) = Refused, "never the source");
      --  The text with its paragraphs, as a web page, rich text and a Word document.
      declare
         HTML_Path : constant String := Temp & "/text.HTML";
         RTF_Path : constant String := Temp & "/text.rtf";
         DOCX_Path : constant String := Temp & "/text.docx";
         Status : Zlib.Status_Code;
         use type Zlib.Status_Code;
         --  A part of the Word document, read back through zlib, which checks its CRC.
         function Part (Name : String) return String is
            Data : constant String := Contents (DOCX_Path);
            Image : Zlib.Byte_Array (0 .. Data'Length - 1);
         begin
            for I in Data'Range loop
               Image (I - Data'First) := Zlib.Byte (Character'Pos (Data (I)));
            end loop;
            declare
               Bytes : constant Zlib.Byte_Array := Zlib.Extract_ZIP (Image, Name, Status);
               Text : String (1 .. Bytes'Length);
            begin
               for I in Text'Range loop
                  Text (I) := Character'Val (Natural (Bytes (Bytes'First + I - 1)));
               end loop;
               return Text;
            end;
         end Part;
      begin
         Assert (Viewer_Page_Files.Save_Text (Store, Doubled, Two, Temp & "/text.odt", True, True) = Refused,
                 "an ending of no text format refused");
         Assert (Viewer_Page_Files.Save_Text (Store, Doubled, Two, HTML_Path, False, True) = Ready
                 and then Viewer_Page_Files.Save_Text (Store, Doubled, Two, RTF_Path, False, True) = Ready
                 and then Viewer_Page_Files.Save_Text (Store, Doubled, Two, DOCX_Path, False, True) = Ready,
                 "the text as HTML, RTF and Word");
         declare
            Page : constant String := Contents (HTML_Path);
            Rich : constant String := Contents (RTF_Path);
         begin
            Assert (Page'Length > 15 and then Page (Page'First .. Page'First + 14) = "<!DOCTYPE html>"
                    and then Count (Page, "<title>two</title>") = 1 and then Count (Page, "Reader") = 1
                    and then Count (Page, "<hr>") = 1, "a web page of both pages: " & Page);
            Assert (Rich (Rich'First .. Rich'First + 5) = "{\rtf1" and then Count (Rich, "Reader") = 1
                    and then Count (Rich, "\page") = 1 and then Count (Rich, "\par}") >= 1
                    and then Rich (Rich'Last - 1) = '}', "rich text of both pages: " & Rich);
         end;
         declare
            Word : constant String := Part ("word/document.xml");
         begin
            Assert (Status = Zlib.Ok and then Count (Word, "<w:t xml:space=""preserve"">Reader") = 1
                    and then Count (Word, "<w:br w:type=""page""/>") = 1,
                    "a Word document of both pages: " & Status'Image & " " & Word);
            Assert (Count (Part ("[Content_Types].xml"), "wordprocessingml.document.main+xml") = 1
                    and then Status = Zlib.Ok and then Count (Part ("_rels/.rels"), "word/document.xml") = 1
                    and then Status = Zlib.Ok, "its package parts");
         end;
         D.Delete_File (HTML_Path);
         D.Delete_File (RTF_Path);
         D.Delete_File (DOCX_Path);
      end;
      --  A heading and two paragraphs recovered from the lines' sizes and gaps.
      declare
         Laid_Out : constant String := Temp & "/layout.pdf";
         Page_Path : constant String := Temp & "/layout.html";
         Output : Ada.Streams.Stream_IO.File_Type;
      begin
         Ada.Streams.Stream_IO.Create (Output, Ada.Streams.Stream_IO.Out_File, Laid_Out);
         Pdflib.Byte_Array'Write (Ada.Streams.Stream_IO.Stream (Output), Fixture_PDFs.Layout);
         Ada.Streams.Stream_IO.Close (Output);
         Assert (Viewer_Page_Files.Save_Text (Store, Inspect (Laid_Out), Laid_Out, Page_Path, False, True) = Ready,
                 "the laid-out page as HTML");
         declare
            Page : constant String := Contents (Page_Path);
         begin
            Assert (Count (Page, "<h1 dir=""auto""><span style=""font-family:'Helvetica',sans-serif;font-size:24pt"">"
                           & "Results</span></h1>") = 1, "the large line a heading in its font and size: " & Page);
            Assert (Count (Page, "<p dir=""auto""><span style=""font-family:'Helvetica',sans-serif;font-size:12pt"">"
                           & "The first part is continued here</span></p>") = 1,
                    "three lines one paragraph, the hyphen joined: " & Page);
            Assert (Count (Page, ">Another part</span></p>") = 1, "the gap a new paragraph: " & Page);
         end;
         D.Delete_File (Page_Path);
         D.Delete_File (Laid_Out);
      end;
      --  Styles, a table, a picture where it stands, and a page of two columns.
      declare
         Rich : constant String := Temp & "/rich.pdf";
         Page_Path : constant String := Temp & "/rich.html";
         RTF_Path : constant String := Temp & "/rich.rtf";
         DOCX_Path : constant String := Temp & "/rich.docx";
         Output : Ada.Streams.Stream_IO.File_Type;
         Status : Zlib.Status_Code;
         use type Zlib.Status_Code;
         function Part (Name : String) return String is
            Data : constant String := Contents (DOCX_Path);
            Image : Zlib.Byte_Array (0 .. Data'Length - 1);
         begin
            for I in Data'Range loop
               Image (I - Data'First) := Zlib.Byte (Character'Pos (Data (I)));
            end loop;
            declare
               Bytes : constant Zlib.Byte_Array := Zlib.Extract_ZIP (Image, Name, Status);
               Text : String (1 .. Bytes'Length);
            begin
               for I in Text'Range loop
                  Text (I) := Character'Val (Natural (Bytes (Bytes'First + I - 1)));
               end loop;
               return Text;
            end;
         end Part;
         function Before (Text, A, B : String) return Boolean is
           (Ada.Strings.Fixed.Index (Text, A) in 1 .. Ada.Strings.Fixed.Index (Text, B) - 1);
      begin
         Ada.Streams.Stream_IO.Create (Output, Ada.Streams.Stream_IO.Out_File, Rich);
         Pdflib.Byte_Array'Write (Ada.Streams.Stream_IO.Stream (Output), Fixture_PDFs.Rich_Layout);
         Ada.Streams.Stream_IO.Close (Output);
         Assert (Viewer_Page_Files.Save_Text (Store, Inspect (Rich), Rich, Page_Path, False, True) = Ready
                 and then Viewer_Page_Files.Save_Text (Store, Inspect (Rich), Rich, RTF_Path, False, True) = Ready
                 and then Viewer_Page_Files.Save_Text (Store, Inspect (Rich), Rich, DOCX_Path, False, True) = Ready,
                 "the rich pages as HTML, RTF and Word");
         declare
            Page : constant String := Contents (Page_Path);
         begin
            Assert (Count (Page, "<h1 dir=""auto""><span style=""font-family:'Helvetica',sans-serif;font-size:20pt;"
                           & "font-weight:bold;color:#FF0000"">Report</span></h1>") = 1,
                    "the red bold heading: " & Page);
            Assert (Count (Page, "<span style=""font-family:'Times',serif;font-size:12pt;font-style:italic"">"
                           & "In brief</span>") = 1, "the italic line in its serif family: " & Page);
            Assert (Count (Page, "<table>") = 1 and then Count (Page, "<tr>") = 3
                    and then Count (Page, "<td dir=""auto"">") = 6 and then Count (Page, ">Ann</span></td>") = 1
                    and then Count (Page, ">45</span></td></tr>") = 1, "three rows of two cells: " & Page);
            Assert (Count (Page, "<img alt="""" style=""width:60pt;height:40pt"" src=""data:image/png;base64,iVBOR")
                    = 1 and then Before (Page, "<img", "After the picture") and then Before (Page, "Bob", "<img"),
                    "the picture, as large as on the page, where it stands: " & Page);
            Assert (Count (Page, "<section style=""column-count:2;column-gap:24pt"">") = 1
                    and then Count (Page, "Left column line 1 text") = 1
                    and then Before (Page, "Left column line 4 text", "Right column line 1 text"),
                    "the second page in two columns, the left one first: " & Page);
         end;
         declare
            Text : constant String := Contents (RTF_Path);
         begin
            Assert (Count (Text, "{\colortbl;\red255\green0\blue0;}") = 1 and then Count (Text, "\cf1") = 1
                    and then Count (Text, "\trowd") = 3 and then Count (Text, "\pngblip") = 1
                    and then Count (Text, "\cols2") = 1 and then Count (Text, "\froman Times;") = 1,
                    "rich text with its colours, table, picture and columns: " & Text);
         end;
         declare
            Word : constant String := Part ("word/document.xml");
            Picture : constant String := Part ("word/media/image1.png");
         begin
            Assert (Status = Zlib.Ok and then Picture'Length > 8
                    and then Picture (Picture'First + 1 .. Picture'First + 3) = "PNG", "the picture's part");
            Assert (Count (Word, "<w:tbl>") = 1 and then Count (Word, "<w:tc>") = 6
                    and then Count (Word, "<a:blip r:embed=""rIdPicture1""/>") = 1
                    and then Count (Word, "<w:cols w:num=""2"" w:space=""720""/>") = 1
                    and then Count (Word, "<w:b/><w:bCs/><w:color w:val=""FF0000""/><w:sz w:val=""40""/>") = 1,
                    "a Word document with its table, picture, columns and styles: " & Word);
            Assert (Count (Part ("word/_rels/document.xml.rels"), "Target=""media/image1.png""") = 1
                    and then Status = Zlib.Ok, "the picture's relationship");
         end;
         --  The same pages as a spreadsheet: the table's cells as cells, each other line a row of its own.
         declare
            CRLF : constant String := [Character'Val (13), Character'Val (10)];
            Sheet_Path : constant String := Temp & "/rich.csv";
            Book_Path : constant String := Temp & "/rich.xlsx";
         begin
            Assert (Viewer_Page_Files.Save_Text (Store, Inspect (Rich), Rich, Sheet_Path, False, True) = Ready
                    and then Viewer_Page_Files.Save_Text (Store, Inspect (Rich), Rich, Book_Path, False, True) = Ready,
                    "the rich pages as CSV and Excel");
            declare
               Sheet : constant String := Contents (Sheet_Path);
               First_Page : constant String := "Report" & CRLF & "In brief" & CRLF & "Name,Age" & CRLF & "Ann,31"
                 & CRLF & "Bob,45" & CRLF & "After the picture" & CRLF & CRLF;
            begin
               Assert (Sheet'Length > First_Page'Length
                       and then Sheet (Sheet'First .. Sheet'First + First_Page'Length - 1) = First_Page
                       and then Count (Sheet, CRLF & CRLF & "Left column line 1 text Left column line 2 text") = 1
                       and then Count (Sheet, "line 4 text" & CRLF & "Right column line 1 text") = 1,
                       "CSV: the first page's rows, an empty line, then the second page: " & Sheet);
            end;
            DOCX_Path_As_Book :
            declare
               Saved : constant String := Contents (Book_Path);
               Output_Book : Ada.Streams.Stream_IO.File_Type;
            begin
               --  Part reads DOCX_Path, so the workbook goes there for reading.
               Ada.Streams.Stream_IO.Create (Output_Book, Ada.Streams.Stream_IO.Out_File, DOCX_Path);
               String'Write (Ada.Streams.Stream_IO.Stream (Output_Book), Saved);
               Ada.Streams.Stream_IO.Close (Output_Book);
               declare
                  First_Sheet : constant String := Part ("xl/worksheets/sheet1.xml");
                  Second_Sheet : constant String := Part ("xl/worksheets/sheet2.xml");
                  Book : constant String := Part ("xl/workbook.xml");
                  function Cell (Reference, Text : String) return String is
                    ("<c r=""" & Reference & """ t=""inlineStr""><is><t xml:space=""preserve"">" & Text
                     & "</t></is></c>");
               begin
                  Assert (Status = Zlib.Ok and then Count (Book, "<sheet name=""Page 1""") = 1
                          and then Count (Book, "<sheet name=""Page 2""") = 1, "Excel: a sheet a page " & Book);
                  Assert (Count (First_Sheet, "<row r=""3"">" & Cell ("A3", "Name") & Cell ("B3", "Age") & "</row>")
                          = 1 and then Count (First_Sheet, Cell ("B5", "45")) = 1
                          and then Count (First_Sheet, Cell ("A6", "After the picture")) = 1
                          and then Count (Second_Sheet, "<c r=""A1"" t=""inlineStr""><is><t xml:space=""preserve"">"
                                          & "Left column line 1 text") = 1
                          and then Count (Second_Sheet, "<c r=""A2"" t=""inlineStr""><is><t xml:space=""preserve"">"
                                          & "Right column line 1 text") = 1,
                          "Excel: the table's cells where they stand " & First_Sheet);
               end;
            end DOCX_Path_As_Book;
            D.Delete_File (Sheet_Path);
            D.Delete_File (Book_Path);
         end;
         D.Delete_File (Page_Path);
         D.Delete_File (RTF_Path);
         D.Delete_File (DOCX_Path);
         D.Delete_File (Rich);
      end;
      D.Delete_File (First);
      D.Delete_File (Second);
      D.Delete_File (Text_Path);
   end;

   --  The document's own comments, as the tab changed them.
   Line.Append (Pdflib.Geometry.Point'(10.0, 10.0));
   Line.Append (Pdflib.Geometry.Point'(60.0, 40.0));
   Assert (Put (Marked, Mark'(Kind => Note, Page => 1, Anchor => (20.0, 30.0), Color => 2,
                              Body_Text => To_Unbounded_String ("own note"), others => <>)), "note");
   Assert (Put (Marked, Mark'(Kind => Rectangle, Page => 1, Anchor => (10.0, 10.0), Color => 4, Width => 3,
                              Strokes => Stroke_Lists.To_Vector (Line, 1), others => <>)), "rectangle");
   Assert (Viewer_Copies.Save (Store, Marked, Original, Annotated, True, True) = Ready, "a PDF with two annotations");
   declare
      Own : constant Snapshot := Inspect (Annotated);
      Removed_At : Natural := 0;
   begin
      Assert (Viewer_Exchange.Save (Store, Own, Annotated, XFDF_Path, True) = Ready, "its comments exported");
      Assert (Viewer_Exchange.Load (Own, Annotated, XFDF_Path, Found, Skipped) = Ready
              and then Natural (Found.Length) = 2 and then Found (1).Kind = Note
              and then To_String (Found (1).Body_Text) = "own note" and then Found (2).Kind = Rectangle,
              "both annotations in the file:" & Found.Length'Image);
      --  Removing the note leaves the rectangle and the other way round; removing the note's pop-up changes nothing.
      for Position in 1 .. 6 loop
         declare
            Changed : Snapshot := Own;
         begin
            Assert (Put_Change (Changed, (Page => 1, Position => Position, Removed => True, others => <>)),
                    "a removal kept");
            Assert (Viewer_Exchange.Save (Store, Changed, Annotated, XFDF_Path, True) = Ready
                    and then Viewer_Exchange.Load (Changed, Annotated, XFDF_Path, Found, Skipped) = Ready,
                    "exported after a removal");
            if Natural (Found.Length) = 1 then
               Assert (Found (1).Kind in Note | Rectangle, "one of the two left");
               Removed_At := Removed_At + (if Found (1).Kind = Rectangle then 1 else 10);
            else
               Assert (Natural (Found.Length) = 2, "a removed pop-up changes nothing:" & Found.Length'Image);
            end if;
         end;
      end loop;
      Assert (Removed_At = 11, "each annotation left out when removed:" & Removed_At'Image);
   end;
   --  A flattened copy (pdflib D70): the note and the rectangle drawn into the page and taken off, so the page alone
   --  looks as the marked page with its annotations does.
   declare
      Flat_Path : constant String := Temp & "/flat.pdf";

      --  Page 1 of the PDF at Path at 72 pixels per inch, with its annotations unless Plain.
      procedure Render (Path : String; Plain : Boolean; Surface : in out Pdflib.Rendering.Surface) is
         Data : constant String := Contents (Path);
         Doc : Pdflib.Documents.Document;
         List : Pdflib.Display_Lists.Display_List;
         Messages : Pdflib.Diagnostics.Diagnostic_List;
         Result : Pdflib.Status;
      begin
         Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                       Pdflib.Limits.Default_Profile, Result, Repair => False);
         Assert (Pdflib."=" (Result, Pdflib.Success), "opens " & Path);
         Doc.Set_Standard_Font_Directory (Viewer_Copies.Standard_Fonts, Result);
         Pdflib.Display_Lists.Build (List, Doc, 1, Messages, Result, Annotations => not Plain);
         Assert (Pdflib."=" (Result, Pdflib.Success), "builds " & Path & " " & Result'Image);
         Pdflib.Rendering.Render (List, 72.0, Surface, Messages, Result);
         Assert (Pdflib."=" (Result, Pdflib.Success), "renders " & Path);
      end Render;

      --  How many pixels of A and B differ by more than 48 in a colour value.
      function Differing (A, B : Pdflib.Rendering.Surface) return Natural is
         Total : Natural := 0;
         function Gap (X, Y : Pdflib.Byte) return Natural is (abs (Integer (X) - Integer (Y)));
      begin
         for Y in 0 .. Natural'Min (Pdflib.Rendering.Height (A), Pdflib.Rendering.Height (B)) - 1 loop
            for X in 0 .. Natural'Min (Pdflib.Rendering.Width (A), Pdflib.Rendering.Width (B)) - 1 loop
               declare
                  P : constant Pdflib.Rendering.Pixel_Value := Pdflib.Rendering.Pixel (A, X, Y);
                  Q : constant Pdflib.Rendering.Pixel_Value := Pdflib.Rendering.Pixel (B, X, Y);
               begin
                  Total := Total + (if Natural'Max (Gap (P.R, Q.R), Natural'Max (Gap (P.G, Q.G), Gap (P.B, Q.B))) > 48
                                    then 1 else 0);
               end;
            end loop;
         end loop;
         return Total;
      end Differing;

      Shown, Flat_Page, Bare : Pdflib.Rendering.Surface;
      Doc : Pdflib.Documents.Document;
      Items : Pdflib.Annotations.Annotation_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
   begin
      --  First from the sample with the tab's marks, which are written in before the page is flattened.
      Assert (Viewer_Flattenings.Save (Store, Marked, Original, Flat_Path, Viewer_Copies.Standard_Fonts,
                                       Pdflib.Annotation_Copies.Fill_Vectors.Empty_Vector, True) = Ready,
              "a flattened copy with the marks");
      Render (Annotated, False, Shown);
      Render (Flat_Path, True, Flat_Page);
      Assert (Differing (Shown, Flat_Page) < 8, "the marks drawn into the flattened page:"
              & Differing (Shown, Flat_Page)'Image);
      --  Then from the copy that has them as annotations already, without marks.
      Assert (Viewer_Flattenings.Save (Store, Inspect (Annotated), Annotated, Flat_Path, Viewer_Copies.Standard_Fonts,
                                       Pdflib.Annotation_Copies.Fill_Vectors.Empty_Vector, True) = Ready,
              "a flattened copy");
      Pdflib.Documents.Open_Memory (Doc, [for C of Contents (Flat_Path) => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "the flattened copy opens " & Result'Image);
      Pdflib.Annotations.Get_Annotations (Doc, 1, Items, Messages, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success) and then Items.Length = 1
              and then Pdflib.Annotations."=" (Items.Element (1).Kind, Pdflib.Annotations.Link),
              "only the document's link left:" & Items.Length'Image);
      Render (Annotated, False, Shown);
      Render (Annotated, True, Bare);
      Render (Flat_Path, True, Flat_Page);
      Assert (Differing (Shown, Bare) > 20, "the annotations show on the marked page:" & Differing (Shown, Bare)'Image);
      Assert (Differing (Shown, Flat_Page) < 8, "the flattened page looks as the marked page with its annotations:"
              & Differing (Shown, Flat_Page)'Image);
      D.Delete_File (Flat_Path);
   end;
   --  The text and page images follow the layers switched in the tab.
   declare
      Layered : constant String := Temp & "/layered.pdf";
      Words : constant String := Temp & "/layered.txt";
      Choices : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices;
   begin
      Assert (F.Write (Layered, [for B of Fixture_PDFs.Layered => Character'Val (B)]), "layered fixture");
      declare
         --  The text saved with Choices, read only once the save is known to have written it.
         function Saved_Text (Label : String; With_Choices : Boolean) return String is
            Saved : constant Outcome :=
              (if With_Choices
               then Viewer_Page_Files.Save_Text (Store, Inspect (Layered), Layered, Words, True, True, Choices)
               else Viewer_Page_Files.Save_Text (Store, Inspect (Layered), Layered, Words, True, True));
         begin
            Assert (Saved = Ready, Label & " saved: " & Saved'Image);
            return Contents (Words);
         end Saved_Text;
      begin
         declare
            Text : constant String := Saved_Text ("the layered text", False);
         begin
            Assert (Count (Text, "Alpha words") = 1 and then Count (Text, "Beta words") = 0,
                    "the text as the document sets its layers: " & Text);
         end;
         Choices (1) := (6, True);
         Choices (2) := (5, False);
         declare
            Text : constant String := Saved_Text ("the switched text", True);
         begin
            Assert (Count (Text, "Alpha words") = 0 and then Count (Text, "Beta words") = 1,
                    "the text as the tab switched them: " & Text);
         end;
      end;
      D.Delete_File (Words);
      D.Delete_File (Layered);
   end;
   D.Delete_File (Two);
   D.Delete_File (Annotated);
   D.Delete_File (XFDF_Path);
end Check_Document_Exports;
