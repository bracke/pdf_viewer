with Ada.Strings.Unbounded;
with Pdflib.Page_Copies;
with Pdflib.Picture_Documents;
with Viewer_Files;

--  @summary
--  New PDFs made of pictures, such as scanned pages or photographs.
--
--  @description
--  Make lists the pictures of a folder, those with a picture's file extension in the folder itself in order of
--  their names, or takes one picture, and writes a new PDF with a page for each through pdflib. It runs on the
--  writer task; nothing is written when a picture cannot be read.
package Viewer_Picture_PDFs is

   --  The largest picture file read, as pdflib takes it.
   Largest_Picture : constant := Pdflib.Page_Copies.Max_Picture_Bytes;

   --  How making the PDF ended.
   --  @enum Written The PDF was written.
   --  @enum No_Pictures The folder has no pictures, or the path is neither a folder nor a picture.
   --  @enum Bad_Picture A picture is too large or cannot be decoded; Failed_Name names it.
   --  @enum Too_Many The folder has more pictures than a document takes.
   --  @enum Target_Exists The new PDF's path is taken, and replacing it was not approved.
   --  @enum Target_Refused The new PDF's path cannot be used, such as one inside the private store.
   --  @enum Failed The PDF could not be written.
   type Outcome is (Written, No_Pictures, Bad_Picture, Too_Many, Target_Exists, Target_Refused, Failed);

   --  Whether a name has a picture's extension, such as .png, .jpg or .webp, in any case.
   --  @param Name The file name.
   --  @return Whether it has.
   function Is_Picture (Name : String) return Boolean;

   --  Makes the PDF.
   --  @param Store The private store, which the PDF may not be written into.
   --  @param Pictures A folder of pictures, or one picture.
   --  @param Path The new PDF.
   --  @param Replace Whether replacing a file at Path was approved.
   --  @param Size The page each picture goes on.
   --  @param Count Receives how many pictures were written, or found when too many.
   --  @param Failed_Name Receives the name of a picture that could not be used.
   --  @return How it ended.
   function Make
     (Store : Viewer_Files.Owner; Pictures, Path : String; Replace : Boolean; Size : Pdflib.Picture_Documents.Paper;
      Count : out Natural; Failed_Name : out Ada.Strings.Unbounded.Unbounded_String) return Outcome;

end Viewer_Picture_PDFs;
