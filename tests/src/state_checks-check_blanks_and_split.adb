with Ada.Directories;
with Pdflib.Testing.Writer;
separate (State_Checks)
--  Blank pages and splits: "b" in a page list reads and writes as a blank page; the tab's blank pages follow
--  their page and stay where a left-out page was; a new PDF's blank page takes the size of the page before it,
--  or after it when it comes first; and a split writes each part to its own numbered file, refused as a whole
--  while one of those files exists.
procedure Check_Blanks_And_Split is
   package Copies renames Pdflib.Page_Copies;
   package P renames Viewer_Page_Copies;
   Path : constant String := Temp & "/blanks.pdf";
   W : Pdflib.Testing.Writer.Writer;
   Pages : Copies.Choice_Vectors.Vector;
   Parts : P.Part_Vectors.Vector;
   Blanks : P.Blank_Counts.Map;
   Left_Out : P.Page_Sets.Set;
   Value : Snapshot;

   --  The page count of the PDF at File and the width of its page Number, or 0 when it does not open.
   procedure Measure (File : String; Number : Positive; Count : out Natural; Width : out Long_Float) is
      Doc : Pdflib.Documents.Document;
      Page : Pdflib.Pages.Page_Descriptor;
   begin
      Count := 0;
      Width := 0.0;
      Pdflib.Documents.Open_File (Doc, File, Pdflib.Limits.Default_Profile, Code, Repair => False);
      if Code = Pdflib.Success then
         Count := Pdflib.Pages.Count (Doc);
         Pdflib.Pages.Get (Doc, Number, Page, Code);
         Width := (if Code = Pdflib.Success then Page.Width else 0.0);
         Doc.Close;
      end if;
   end Measure;

   Count : Natural;
   Width : Long_Float;

   --  Page lists, the tab's blank pages and the split's names, without files.
   procedure Check_Lists is
   begin
      Assert (P.Parse ("1, b, 3-2, B", 3, Pages) and then Natural (Pages.Length) = 5 and then Pages (2).Blank
              and then Pages (5).Blank and then not Pages (3).Blank and then Pages (3).Page = 3,
              "b reads as a blank page");
      Assert (P.Image (Pages) = "1, b, 3-2, b", "blank pages written back as b: " & P.Image (Pages));
      Assert (P.Parse ("b, b", 3, Pages) and then Natural (Pages.Length) = 2, "blank pages may repeat");
      Blanks.Insert (0, 1);
      Blanks.Insert (2, 2);
      Left_Out.Insert (2);
      Pages := P.Kept (Copies.Choice_Vectors.Empty_Vector, 3, Left_Out, Blanks);
      Assert (P.Image (Pages) = "b, 1, b, b, 3", "the tab's blank pages in place: " & P.Image (Pages));
      Left_Out.Insert (1);
      Left_Out.Insert (3);
      Assert (P.Kept (Copies.Choice_Vectors.Empty_Vector, 3, Left_Out, Blanks).Is_Empty,
              "only blank pages make no new PDF");
      Assert (P.Parse_Parts ("1-2 / b, 3", 3, Parts) and then Natural (Parts.Length) = 2
              and then Natural (Parts (2).Length) = 2 and then Parts (2) (1).Blank, "a split's parts read");
      Assert (not P.Parse_Parts ("1 /", 3, Parts) and then not P.Parse_Parts ("1 / 9", 3, Parts),
              "an empty or wrong part is refused");
      Assert (P.Halves (5) = "1-3 / 4-5" and then P.Halves (2) = "1 / 2" and then P.Halves (1) = "1",
              "a split proposes halves");
      Assert (P.Part_Path ("/x/book.pdf", 2) = "/x/book-2.pdf", "parts numbered before .pdf");
   end Check_Lists;
begin
   Check_Lists;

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
   Value := Inspect (Path);
   Assert (P.Parse ("1, b, 3", 3, Pages)
           and then P.Save (Store, Value, Path, "", Temp & "/with-blank.pdf", Pages, False) = Ready,
           "a new PDF with a blank page");
   Measure (Temp & "/with-blank.pdf", 2, Count, Width);
   Assert (Count = 3 and then Width = 100.0, "the blank page is page 2, as wide as page 1:" & Width'Image);

   Assert (P.Parse_Parts ("1-2 / b, 3", 3, Parts)
           and then P.Split (Store, Value, Path, Temp & "/part.pdf", Parts, False, Copies.Choice_Vectors.Empty_Vector)
             = Ready, "split into two");
   Measure (Temp & "/part-1.pdf", 2, Count, Width);
   Assert (Count = 2 and then Width = 200.0, "part 1 holds pages 1 and 2");
   Measure (Temp & "/part-2.pdf", 1, Count, Width);
   Assert (Count = 2 and then Width = 300.0, "part 2 starts with a blank page as wide as page 3");
   Ada.Directories.Delete_File (Temp & "/part-1.pdf");
   Assert (P.Split (Store, Value, Path, Temp & "/part.pdf", Parts, False, Copies.Choice_Vectors.Empty_Vector)
             = Exists and then not Ada.Directories.Exists (Temp & "/part-1.pdf"),
           "a taken part name stops the split before anything is written");
   Ada.Directories.Delete_File (Temp & "/with-blank.pdf");
   Ada.Directories.Delete_File (Temp & "/part-2.pdf");
   Ada.Directories.Delete_File (Path);
end Check_Blanks_And_Split;
