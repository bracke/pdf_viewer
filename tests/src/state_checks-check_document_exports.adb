with Ada.Streams;
with Pdflib.Page_Copies.Redactions;
with Imagelib;
with Viewer_Exchange;
with Viewer_Redactions;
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
   function Contents (Path : String) return String is (To_String (F.Read (Path, 16 * 1_048_576)));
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
   D.Delete_File (Two);
   D.Delete_File (Annotated);
   D.Delete_File (XFDF_Path);
end Check_Document_Exports;
