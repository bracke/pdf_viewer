with Pdflib;

--  A synthetic PDF with one embedded text file, one external file reference and
--  a file pinned to page 1 by an annotation.
package Attachment_Fixture is
   --  The document.
   --  @return Its bytes.
   function Bytes return Pdflib.Byte_Array;
end Attachment_Fixture;
