with Pdflib.Annotation_Copies;
with Viewer_Files;
with Viewer_State;

--  Flattened copies of a document (pdflib SPECIFICATION D70): the marks and filled-in fields are written into
--  the document first, then every annotation but the links and every form field is drawn into its page, so none
--  of them can be changed any more, and the form is left out. The new file goes through the same path checks as
--  the other exports; the source is never written.
package Viewer_Flattenings is

   --  Writes a flattened copy of Source to Path.
   --  @param Store Private directory to protect.
   --  @param Value The document's state: its fingerprint, and the marks and annotation changes to keep.
   --  @param Source The document's path.
   --  @param Path Where the copy goes.
   --  @param Fonts The standard font directory, for the marks' text.
   --  @param Fills Field values entered in the tab.
   --  @param Replace Whether an existing file may be replaced.
   --  @return Ready; Refused when the document does not allow changes, or has marks and opens only with a
   --  password; otherwise as for the other exports.
   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path, Fonts : String;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector; Replace : Boolean) return Viewer_State.Outcome;

end Viewer_Flattenings;
