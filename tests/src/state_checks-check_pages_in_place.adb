with Hostkit.Metadata;
with Pdflib.Testing.Writer;
separate (State_Checks)
--  "Save page changes into this PDF": three pages 100, 200 and 300 wide are rewritten in place as page 3, then
--  page 1 turned a quarter, page 2 left out. The file keeps its permission bits and opens strictly with those two
--  pages; a second rewrite from the old fingerprint is refused and leaves the file as it is.
procedure Check_Pages_In_Place is
   Path : constant String := Temp & "/arranged.pdf";
   W : Pdflib.Testing.Writer.Writer;
   Pages : Pdflib.Page_Copies.Choice_Vectors.Vector;
   Before : Snapshot;
   Known : Boolean := False;
   Mode : Natural;
   Doc : Pdflib.Documents.Document;
   Page : Pdflib.Pages.Page_Descriptor;
begin
   W.Header;
   W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
   W.Object (2, "<< /Type /Pages /Kids [3 0 R 4 0 R 5 0 R] /Count 3 >>");
   W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 100 50] >>");
   W.Object (4, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 50] >>");
   W.Object (5, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 50] >>");
   W.Classic_Xref ("<< /Size 6 /Root 1 0 R >>");
   declare
      Bytes : constant Pdflib.Byte_Array := W.Bytes;
   begin
      Assert (F.Write (Path, [for B of Bytes => Character'Val (B)]), "three pages written");
   end;
   Mode := Hostkit.Metadata.File_Permission_Bits (Path, Known);
   Assert (Known, "permission bits read");
   Before := Inspect (Path);
   Pages.Append (Pdflib.Page_Copies.Page_Choice'(Source => 1, Page => 3, Turn => 0, others => <>));
   Pages.Append (Pdflib.Page_Copies.Page_Choice'(Source => 1, Page => 1, Turn => 1, others => <>));
   Assert (Viewer_Page_Copies.Save_In_Place (Before, Path, Pages, Pdflib.Page_Copies.Choice_Vectors.Empty_Vector,
                                             Viewer_Outline_Edits.Item_Vectors.Empty_Vector, False) = Ready,
           "pages saved into the file");
   Assert (Hostkit.Metadata.File_Permission_Bits (Path, Known) = Mode and then Known, "permission bits kept");
   Pdflib.Documents.Open_File (Doc, Path, Pdflib.Limits.Default_Profile, Code, Repair => False);
   Assert (Code = Pdflib.Success and then Pdflib.Pages.Count (Doc) = 2, "the file holds the two pages kept");
   Pdflib.Pages.Get (Doc, 1, Page, Code);
   Assert (Code = Pdflib.Success and then Page.Width = 300.0 and then Page.Rotation = 0, "page 3 first");
   Pdflib.Pages.Get (Doc, 2, Page, Code);
   Assert (Code = Pdflib.Success and then Page.Rotation = 90 and then (Page.Width = 100.0 or else Page.Height = 100.0),
           "page 1 second, turned");
   Doc.Close;
   Assert (Viewer_Page_Copies.Save_In_Place (Before, Path, Pages, Pdflib.Page_Copies.Choice_Vectors.Empty_Vector,
                                             Viewer_Outline_Edits.Item_Vectors.Empty_Vector, False) /= Ready,
           "a rewrite from the old fingerprint is refused");
   Pdflib.Documents.Open_File (Doc, Path, Pdflib.Limits.Default_Profile, Code, Repair => False);
   Assert (Code = Pdflib.Success and then Pdflib.Pages.Count (Doc) = 2, "the file is left as it was");
   Doc.Close;
end Check_Pages_In_Place;
