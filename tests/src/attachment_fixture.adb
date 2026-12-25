with Pdflib.Testing.Writer;

package body Attachment_Fixture is
   function Bytes return Pdflib.Byte_Array is
      W : Pdflib.Testing.Writer.Writer;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R /Names << /EmbeddedFiles << /Names [(a) 5 0 R (b) 7 0 R] >> >> >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Annots [4 0 R] >>");
      W.Object (4, "<< /Type /Annot /Subtype /FileAttachment /Rect [10 10 30 30] /FS 8 0 R >>");
      W.Object (5, "<< /Type /Filespec /UF (../notes:1.txt) /Desc (Meeting notes) /EF << /F 6 0 R >> >>");
      W.Stream (6, "/Type /EmbeddedFile /Params << /Size 5 >>", "Hello");
      W.Object (7, "<< /Type /Filespec /F (elsewhere.pdf) >>");
      W.Object (8, "<< /Type /Filespec /F (pin.bin) /EF << /F 9 0 R >> >>");
      W.Stream (9, "/Type /EmbeddedFile", "PIN");
      W.Classic_Xref ("<< /Size 10 /Root 1 0 R >>");
      return W.Bytes;
   end Bytes;
end Attachment_Fixture;
