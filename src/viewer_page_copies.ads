with Pdflib.Page_Copies;
with Viewer_Files;
with Viewer_State;

--  New PDFs of a document's chosen pages, or of the document with another appended (pdflib SPECIFICATION D47).
--  The sources are never written; the new file goes through the same path checks as the other exports.
package Viewer_Page_Copies is

   --  Reads a page list such as "3, 1-2, 9-7": page numbers and ranges in either direction, separated by commas
   --  or semicolons, spaces ignored.
   --  @param Text The list as typed.
   --  @param Count The document's page count.
   --  @param Pages Receives the pages in order, all from the first source.
   --  @return Whether every entry is a page from 1 to Count, none repeats, and there are 1 to
   --  Pdflib.Page_Copies.Max_Pages of them.
   function Parse (Text : String; Count : Positive; Pages : out Pdflib.Page_Copies.Choice_Vectors.Vector)
                   return Boolean;

   --  The list naming every page in order.
   --  @param Count The document's page count.
   --  @return "1-Count", or "1" for one page.
   function All_Pages (Count : Positive) return String;

   --  Writes a new PDF to Path: Pages of Source when Other is empty, else every page of Source followed by
   --  every page of Other.
   --  @param Store Private directory the path may not be in.
   --  @param Value The source's state, for its fingerprint.
   --  @param Source The open document's path.
   --  @param Other The document to append, or "".
   --  @param Path The new file, ending in .pdf; it may be neither source.
   --  @param Pages The chosen pages of Source, used when Other is empty.
   --  @param Replace Whether an existing file may be replaced.
   --  @return Ready when written; Exists when Path exists and Replace is False; Refused for an encrypted,
   --  changed or unsuitable source or path; Failed otherwise.
   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Other, Path : String;
      Pages : Pdflib.Page_Copies.Choice_Vectors.Vector; Replace : Boolean) return Viewer_State.Outcome;

end Viewer_Page_Copies;
