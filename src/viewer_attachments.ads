with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Pdflib;
with Pdflib.Cancellation;
with Pdflib.Documents;
with Pdflib.Geometry;

--  Inert summaries of a document's attached files. Attachments are only ever
--  saved to a file the user names; the viewer never opens or runs them.
package Viewer_Attachments is
   --  One attached file.
   --  @field Index Its position for Pdflib.Attachments.Read_Attachment.
   --  @field Name Its file name, safe UTF-8.
   --  @field Description Its description, safe UTF-8.
   --  @field Size The stated size in bytes, when Size_Known.
   --  @field Size_Known Whether the document states a size.
   --  @field Page The page of an annotation that carries it, else 0.
   --  @field Placed Whether Rect holds that annotation's place.
   --  @field Rect The annotation's place in canonical page space.
   --  @field Embedded Whether its bytes are in the document, so it can be saved.
   --  @field Exact Its file name as the document gives it, exact UTF-8, for a copy that leaves it out.
   --  @field Listed Whether it is in the document's own list of files, so a copy can leave it out.
   type Summary is record
      Index : Positive := 1;
      Name, Description : Ada.Strings.Unbounded.Unbounded_String;
      Size : Pdflib.Byte_Count := 0;
      Size_Known : Boolean := False;
      Page : Natural := 0;
      Placed : Boolean := False;
      Rect : Pdflib.Geometry.Rectangle;
      Embedded : Boolean := False;
      Exact : Ada.Strings.Unbounded.Unbounded_String;
      Listed : Boolean := False;
   end record;
   --  Attachments in listing order.
   package Lists is new Ada.Containers.Vectors (Positive, Summary);
   --  The most attachments shown for one document.
   Most_Attachments : constant := 256;
   --  List the document's attachments.
   --  @param Doc An open document.
   --  @param Cancel Worker cancellation token.
   --  @param Value The summaries.
   --  @param Partial Listing failed or was capped.
   procedure Read
     (Doc : Pdflib.Documents.Document; Cancel : Pdflib.Cancellation.Token_Access; Value : out Lists.Vector;
      Partial : out Boolean);
   --  A plain file name for saving an attachment: its last path component with control
   --  characters, separators and characters Windows refuses replaced, at most 120 bytes,
   --  and never empty, "." or "..".
   --  @param Name The attachment's name, UTF-8.
   --  @return The file name.
   function File_Name (Name : String) return String;
end Viewer_Attachments;
