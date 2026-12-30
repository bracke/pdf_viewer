with Ada.Containers.Indefinite_Vectors;
with Pdflib.Text;

--  A document's text as a word processor or browser reads it: paragraphs and headings recovered from the lines
--  pdflib extracts, written as HTML, RTF or Word (.docx), chosen by the file's ending, or as plain text.
package Viewer_Document_Files is

   --  A text file format.
   --  @enum Plain UTF-8 text, a form feed between pages.
   --  @enum HTML A web page: headings, paragraphs and a rule between pages.
   --  @enum RTF Rich text: headings in bold and larger, page breaks between pages.
   --  @enum DOCX A Word document (Office Open XML): as RTF.
   type Text_Format is (Plain, HTML, RTF, DOCX);

   --  Whether a path ends in .txt, .html, .htm, .rtf or .docx, in any case.
   --  @param Path The path.
   --  @return True for one of them.
   function Is_Text_Path (Path : String) return Boolean;

   --  The format a path's ending names.
   --  @param Path A path for which Is_Text_Path holds.
   --  @return Its format.
   function Format_Of (Path : String) return Text_Format
   with Pre => Is_Text_Path (Path);

   --  What a block of text is.
   --  @enum Paragraph Body text.
   --  @enum Heading A line set clearly larger than the page's body text.
   --  @enum Title A line set much larger: at least 1.6 times the body text.
   --  @enum Page_Break The start of the next page.
   type Block_Kind is (Paragraph, Heading, Title, Page_Break);

   --  A block and its text.
   --  @field Kind What it is.
   --  @field Text Its text, lines joined with spaces; "" for a page break.
   type Block (Size : Natural) is record
      Kind : Block_Kind := Paragraph;
      Text : Wide_Wide_String (1 .. Size);
   end record;

   package Block_Vectors is new Ada.Containers.Indefinite_Vectors (Positive, Block);

   --  The paragraphs and headings of one page's text. Lines go into one paragraph while they are of a size and the
   --  gap between them is less than 0.8 of a line; a line ending in a hyphen is joined to the next without it.
   --  @param Data The page's text.
   --  @param Blocks Receives the page's blocks.
   procedure Add_Page (Data : Pdflib.Text.Extracted_Text; Blocks : in out Block_Vectors.Vector);

   --  The blocks written in a format.
   --  @param Blocks The document's blocks, page breaks between pages.
   --  @param Format The format; not Plain.
   --  @param Title The document's name, for HTML's title.
   --  @param Ok False when the file cannot be made.
   --  @return The file's bytes.
   function Written
     (Blocks : Block_Vectors.Vector; Format : Text_Format; Title : String; Ok : out Boolean) return String
   with Pre => Format /= Plain;

end Viewer_Document_Files;
