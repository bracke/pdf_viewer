with Pdflib.Archival_Copies;
with Pdflib.Testing.Writer;
with Viewer_Batch;
with Viewer_Copies;
separate (State_Checks)
--  Batch copies: a copy of each PDF of a folder and of the folders inside it written under the same path below the
--  target, a damaged PDF passed over, a copy a PDF/A copy cannot be made of refused, no copy replaced when the batch
--  runs again, the copies below a target inside the folder not taken, and a missing folder and bad targets refused.
procedure Check_Batch is
   package B renames Viewer_Batch;
   use type B.Outcome;
   Folder : constant String := Temp & "/batch";
   Target : constant String := Temp & "/batch-copies";

   --  A one-page PDF drawing a box in Colour, such as "0.5 g" or "0 0 0 1 k".
   function Document (Colour : String) return String is
      W : Pdflib.Testing.Writer.Writer;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Contents 4 0 R >>");
      W.Stream (4, "", Colour & " 20 20 100 100 re f");
      W.Classic_Xref ("<< /Size 5 /Root 1 0 R >>");
      return [for B of W.Bytes => Character'Val (B)];
   end Document;

   function Starts_As_PDF (Path : String) return Boolean is
     (D.Exists (Path) and then Slice (F.Read (Path), 1, 5) = "%PDF-");

   --  How a batch from From to To ends, when it writes nothing.
   function Refusal (From, To : String) return B.Outcome is
      Nothing : B.Summary;
      Ended : constant B.Outcome := B.Run (Store, From, To, "", B.Smaller, Pdflib.Archival_Copies.A_2B, Nothing);
   begin
      Assert (Nothing.Written = 0, "nothing written");
      return Ended;
   end Refusal;

   Done : B.Summary;
   Outcome : B.Outcome;
   Grey : constant String := Document ("0.5 g");
begin
   D.Create_Path (Folder & "/inner");
   Assert (F.Write (Folder & "/a.pdf", Grey) and then F.Write (Folder & "/inner/c.pdf", Grey)
           and then F.Write (Folder & "/inked.pdf", Document ("0 0 0 1 k"))
           and then F.Write (Folder & "/broken.pdf", "%PDF-1.4 not a document")
           and then F.Write (Folder & "/notes.txt", "not a PDF"), "batch fixtures");
   Outcome := B.Run (Store, Folder, Target, Viewer_Copies.Standard_Fonts, B.Fast_Web_View, Pdflib.Archival_Copies.A_2B,
                     Done);
   Assert (Outcome = B.Done and then Done.Written = 3 and then Done.Skipped = 1 and then Done.Refused = 0
           and then Done.Complete,
           "three fast web view copies, the damaged file passed over:" & Done.Written'Image & Done.Skipped'Image
           & Done.Refused'Image);
   Assert (Starts_As_PDF (Target & "/a.pdf") and then Starts_As_PDF (Target & "/inner/c.pdf")
           and then Starts_As_PDF (Target & "/inked.pdf") and then not D.Exists (Target & "/broken.pdf")
           and then not D.Exists (Target & "/notes.txt"), "each copy under the same path below the target");
   Assert (To_String (F.Read (Folder & "/a.pdf")) = Grey, "the source is unchanged");
   Assert (Index (F.Read (Target & "/a.pdf"), "/Linearized") > 0, "the copies are laid out for fast web view");
   --  Again into the same folder: no copy replaced.
   Outcome := B.Run (Store, Folder, Target, Viewer_Copies.Standard_Fonts, B.Smaller, Pdflib.Archival_Copies.A_2B,
                     Done);
   Assert (Outcome = B.Done and then Done.Written = 0 and then Done.Skipped = 4,
           "no copy replaced:" & Done.Written'Image & Done.Skipped'Image);
   Assert (Index (F.Read (Target & "/a.pdf"), "/Linearized") > 0, "the first copy kept");
   --  PDF/A copies into a folder inside the one copied: device CMYK without a CMYK profile is refused.
   Outcome := B.Run (Store, Folder, Folder & "/archive", Viewer_Copies.Standard_Fonts, B.PDF_A,
                     Pdflib.Archival_Copies.A_2U, Done);
   Assert (Outcome = B.Done and then Done.Written = 2 and then Done.Refused = 1 and then Done.Skipped = 1,
           "two PDF/A copies, one refused:" & Done.Written'Image & Done.Refused'Image & Done.Skipped'Image);
   Assert (Index (F.Read (Folder & "/archive/a.pdf"), "<pdfaid:conformance>U<") > 0
           and then not D.Exists (Folder & "/archive/inked.pdf"), "the PDF/A-2u copies, nothing for the refused one");
   --  Into that folder again: only the refused file gets a copy, and the copies already there are not taken.
   Outcome := B.Run (Store, Folder, Folder & "/archive", Viewer_Copies.Standard_Fonts, B.Flattened,
                     Pdflib.Archival_Copies.A_2B, Done);
   Assert (Outcome = B.Done and then Done.Written = 1 and then Done.Skipped = 3
           and then D.Exists (Folder & "/archive/inked.pdf") and then not D.Exists (Folder & "/archive/archive"),
           "the copies below the target not taken:" & Done.Written'Image & Done.Skipped'Image);
   Assert (Refusal (Folder & "/missing", Target) = B.No_Folder, "a missing folder refused");
   Assert (Refusal (Folder, Folder) = B.Bad_Target, "the folder itself refused as the target");
   Assert (Refusal (Folder, Folder & "/notes.txt") = B.Bad_Target, "a file refused as the target");
   Assert (Refusal (Folder, "") = B.Bad_Target, "an empty target refused");
   D.Delete_Tree (Folder);
   D.Delete_Tree (Target);
end Check_Batch;
