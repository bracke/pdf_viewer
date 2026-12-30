with Viewer_Exchange;
with Viewer_Stamp_Text;
separate (State_Checks)
--  Copies with text on every page (pdflib D61) and comments exchanged as XFDF and FDF files (pdflib D62): a footer,
--  a watermark and Bates numbers are written into new PDFs and text pdflib cannot draw is refused; the marks
--  are written to both formats and read back as the same marks, which join the document as one step to undo.
procedure Check_Stamps_And_Comments is
   use type Pdflib.Page_Copies.Stamp_Place;
   Stamped : constant String := Temp & "/stamped.pdf";
   XFDF_Path : constant String := Temp & "/comments.xfdf";
   FDF_Path : constant String := Temp & "/comments.fdf";
   Marked : Snapshot := Inspect (Original);

   function Has (Path, Part : String) return Boolean is
     (Ada.Strings.Fixed.Index (To_String (F.Read (Path, 16 * 1_048_576)), Part) > 0);

   function Stamping (Text : Wide_Wide_String; Place : Pdflib.Page_Copies.Stamp_Place)
     return Pdflib.Page_Copies.Stamping
   is
      Result : Pdflib.Page_Copies.Stamping;
   begin
      Result.Stamps.Append
        (Pdflib.Page_Copies.Page_Stamp'
           (Text => Ada.Strings.Wide_Wide_Unbounded.To_Unbounded_Wide_Wide_String (Text), Place => Place,
            Size => (if Place = Pdflib.Page_Copies.Across then 0.0 else 10.0), others => <>));
      return Result;
   end Stamping;

   function Stroke (A, B : Pdflib.Geometry.Point) return Stroke_Lists.Vector is
      Line : Point_Lists.Vector;
   begin
      Line.Append (A);
      Line.Append (B);
      return Stroke_Lists.To_Vector (Line, 1);
   end Stroke;

   type Paths is array (1 .. 2) of Unbounded_String;
   Bates : Pdflib.Page_Copies.Stamping := Stamping ("{bates}", Pdflib.Page_Copies.Bottom_Right);
   Found : Marks.Vector;
   Skipped, Added : Natural;
   Before : Natural;
begin
   --  Stamped copies.
   Assert (Viewer_Page_Copies.Save_Stamped
             (Store, Marked, Original, Stamped, Stamping ("Page {page} of {pages}", Pdflib.Page_Copies.Bottom_Center),
              True) = Ready, "a copy with a footer");
   Assert (Has (Stamped, "/PdflibStamp") and then Has (Stamped, "(Page 1 of" & Marked.Pages'Image & ")"),
           "the footer on page 1");
   Assert (Viewer_Page_Copies.Save_Stamped
             (Store, Marked, Original, Stamped, Stamping ("DRAFT", Pdflib.Page_Copies.Across), True) = Ready
           and then Has (Stamped, "(DRAFT)"), "a copy with a watermark");
   Bates.Bates_Start := 41;
   Bates.Bates_Digits := 4;
   Assert (Viewer_Page_Copies.Save_Stamped (Store, Marked, Original, Stamped, Bates, True) = Ready
           and then Has (Stamped, "(0041)"), "a copy with Bates numbers from 0041");
   Assert (Viewer_Page_Copies.Save_Stamped
             (Store, Marked, Original, Stamped, Stamping ([1 => Wide_Wide_Character'Val (16#3A9#)],
                                                          Pdflib.Page_Copies.Top_Center), True) = Refused,
           "text Helvetica cannot draw refused");
   --  Other alphabets, laid out for display and drawn in the bundled font (pdflib D64).
   declare
      function W (Code : Natural) return Wide_Wide_Character is (Wide_Wide_Character'Val (Code));
      Font : constant Viewer_Stamp_Text.Font_Lists.Vector :=
        Viewer_Stamp_Text.Font_Lists.To_Vector (Root & "share/fonts/DejaVuSans.ttf", 1);
      Shalom : constant Wide_Wide_String := [W (16#5E9#), W (16#5DC#), W (16#5D5#), W (16#5DD#)];
      Salam : constant Wide_Wide_String := [W (16#633#), W (16#644#), W (16#627#), W (16#645#)];
      Greek : constant Wide_Wide_String := [W (16#3A9#), W (16#3A3#)];
      Shown : constant Wide_Wide_String := Viewer_Stamp_Text.Display_Order (Salam);
      Backwards : constant Wide_Wide_String := [W (16#5DD#), W (16#5D5#), W (16#5DC#), W (16#5E9#)];
      Text_Path : constant String := Temp & "/stamped.txt";
      Copy : Snapshot;
      Noted : Snapshot := Inspect (Original);
      Noted_Path : constant String := Temp & "/noted.pdf";
      Latin_Note : Pdflib.Annotation_Copies.Markup_Vectors.Vector;
   begin
      Assert (Viewer_Stamp_Text.Display_Order (Shalom & " {page}") = "{page} " & Backwards,
              "Hebrew shown right to left, the page number at its end");
      Assert (Viewer_Stamp_Text.Display_Order ("{page} " & Shalom) = Backwards & " {page}",
              "a line of Hebrew starting with the page number");
      Assert (Shown'Length in 3 .. 4
              and then (for all C of Shown => Wide_Wide_Character'Pos (C) in 16#FB50# .. 16#FEFF#),
              "Arabic letters in their joined forms");
      Assert (Viewer_Stamp_Text.Display_Order ("Page {page} of {pages}") = "Page {page} of {pages}", "Latin as it is");
      Assert (Ada.Strings.Unbounded.Length
                (Viewer_Stamp_Text.Prepared (Stamping ("Page {page}", Pdflib.Page_Copies.Top_Center), Font).Font_File)
              = 0, "Latin text left for Helvetica");
      Assert (Ada.Strings.Unbounded.To_String
                (Viewer_Stamp_Text.Prepared
                   (Stamping (Greek, Pdflib.Page_Copies.Top_Center),
                    Viewer_Stamp_Text.Font_Lists."&"
                      (Viewer_Stamp_Text.Font_Lists.To_Vector (Temp & "/no-such-font.ttf", 1), Font)).Font_File)
              = Font.First_Element, "a missing font passed over for the next");
      Assert (Viewer_Page_Copies.Save_Stamped
                (Store, Marked, Original, Stamped,
                 Stamping (Greek & " " & Shalom & " " & Salam & " {page}", Pdflib.Page_Copies.Bottom_Center), True,
                 Font) = Ready, "a footer in Greek, Hebrew and Arabic");
      Assert (Has (Stamped, "/FontFile2") and then Has (Stamped, "/Identity-H"), "the font embedded");
      Copy := Inspect (Stamped);
      Assert (Viewer_Page_Files.Save_Text (Store, Copy, Stamped, Text_Path, True, True) = Ready
              and then Has (Text_Path, Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Greek)),
              "the Greek read back from the copy");
      Assert (Viewer_Page_Copies.Save_Stamped
                (Store, Marked, Original, Stamped, Stamping ([1 => W (16#4E00#)], Pdflib.Page_Copies.Across), True,
                 Font) = Refused, "a character the font lacks refused");

      --  Comments in other alphabets, drawn in an embedded font (pdflib D65).
      Latin_Note.Append (Pdflib.Annotation_Copies.Markup'
                           (Kind => Pdflib.Annotation_Copies.Free_Text, Box => ((10.0, 10.0), (90.0, 40.0)),
                            Contents => To_Unbounded_String ("Caf" & Character'Val (16#C3#) & Character'Val (16#A9#)),
                            others => <>));
      Assert (Ada.Strings.Unbounded.Length
                (Viewer_Stamp_Text.Appearance
                   (Latin_Note, Pdflib.Annotation_Copies.Fill_Vectors.Empty_Vector, Font).Font_File) = 0,
              "Latin comments left for Helvetica");
      Assert (Put (Noted, Mark'(Kind => Text_Box, Page => 1, Anchor => (20.0, 20.0),
                                Body_Text => To_Unbounded_String
                                  (Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Shalom & " " & Salam)),
                                Strokes => Stroke ((20.0, 20.0), (180.0, 60.0)), others => <>)), "a Hebrew text box");
      Assert (Viewer_Copies.Save (Store, Noted, Original, Noted_Path, True, True) = Ready
              and then Has (Noted_Path, "/PdflibEmbeddedFont") and then Has (Noted_Path, "/FontFile2"),
              "the text box drawn in an embedded font");
   end;
   Assert (Viewer_Page_Copies.Save_Stamped
             (Store, Marked, Original, Stamped, Stamping ("x", Pdflib.Page_Copies.Top_Center), False) = Exists,
           "an existing copy kept without approval");
   Assert (Viewer_Page_Copies.Save_Stamped
             (Store, Marked, Original, Original, Stamping ("x", Pdflib.Page_Copies.Top_Center), True) = Refused,
           "never the source");

   --  Comments out and back.
   Assert (Viewer_Exchange.Save (Store, Marked, Original, XFDF_Path, True) = Refused, "no marks, no file");
   Assert (Put (Marked, Mark'(Kind => Note, Page => 1, Anchor => (20.0, 30.0), Color => 2,
                              Body_Text => To_Unbounded_String ("a note & more"), others => <>)), "note");
   Assert (Put (Marked, Mark'(Kind => Rectangle, Page => 1, Anchor => (10.0, 10.0), Color => 4, Width => 3,
                              Strokes => Stroke ((10.0, 10.0), (60.0, 40.0)), others => <>)), "rectangle");
   Assert (Put (Marked, Mark'(Kind => Arrow, Page => 1, Anchor => (5.0, 5.0),
                              Strokes => Stroke ((5.0, 5.0), (90.0, 70.0)), others => <>)), "arrow");
   Assert (Put (Marked, Mark'(Kind => Stamp, Page => 1, Anchor => (100.0, 100.0),
                              Body_Text => To_Unbounded_String ("Checked"),
                              Strokes => Stroke ((100.0, 100.0), (180.0, 130.0)), others => <>)), "stamp");
   Assert (Viewer_Exchange.Save (Store, Marked, Original, XFDF_Path, True) = Ready
           and then Has (XFDF_Path, "<xfdf ") and then Has (XFDF_Path, "a note &amp; more"), "an XFDF file");
   Assert (Viewer_Exchange.Save (Store, Marked, Original, FDF_Path, True) = Ready
           and then Has (FDF_Path, "%FDF-1.2"), "an FDF file");
   Assert (Viewer_Exchange.Save (Store, Marked, Original, Temp & "/comments.txt", True) = Refused,
           "another ending refused");
   Assert (Viewer_Exchange.Save (Store, Marked, Original, FDF_Path, False) = Exists,
           "an existing file kept without approval");
   for Exported of Paths'[To_Unbounded_String (XFDF_Path), To_Unbounded_String (FDF_Path)] loop
      declare
         Path : constant String := To_String (Exported);
      begin
         Assert (Viewer_Exchange.Load (Marked, Original, Path, Found, Skipped) = Ready and then Skipped = 0,
                 Path & " read");
         Assert (Natural (Found.Length) = 4, Path & " gave" & Found.Length'Image & " marks");
         Assert (Found (1).Kind = Note and then To_String (Found (1).Body_Text) = "a note & more"
                 and then Found (1).Color = 2, Path & ": the note, its text and colour");
         Assert (Found (2).Kind = Rectangle and then Found (2).Width = 3 and then Found (2).Color = 4
                 and then abs (Found (2).Strokes (1) (2).X - 60.0) < 0.01, Path & ": the rectangle");
         Assert (Found (3).Kind = Arrow and then abs (Found (3).Strokes (1) (2).Y - 70.0) < 0.01, Path & ": the arrow");
         Assert (Found (4).Kind = Stamp and then To_String (Found (4).Body_Text) = "Checked", Path & ": the stamp");
      end;
   end loop;
   Before := Marked.Entries.Last_Index;
   Added := Put_All (Marked, Found);
   Assert (Added = 4 and then Marked.Entries.Last_Index = Before + 4
           and then Marked.Entries (Before + 1).Id /= Marked.Entries (Before - 3).Id, "the marks added, new ones");
   Assert (Undo (Marked) and then Marked.Entries.Last_Index = Before, "added as one step to undo");
   Assert (Viewer_Exchange.Load (Marked, Original, Original, Found, Skipped) = Refused and then Found.Is_Empty,
           "a PDF is no comments file");
   Assert (Viewer_Exchange.Load (Marked, Original, Temp & "/missing.xfdf", Found, Skipped) = Refused,
           "a missing file refused");
   D.Delete_File (Stamped);
   D.Delete_File (XFDF_Path);
   D.Delete_File (FDF_Path);
end Check_Stamps_And_Comments;
