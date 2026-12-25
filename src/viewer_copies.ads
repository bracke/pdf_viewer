with Pdflib.Annotation_Copies;
with Viewer_Files;
with Viewer_State;
--  Save a new copy of the PDF with the local highlights and notes added as PDF
--  annotations. The source PDF is never written: pdflib hands over its bytes and
--  one appended update, and the copy goes to a user-selected path through the
--  same checks as other exports.
package Viewer_Copies is
   --  The marks as annotations: one highlight for each page a highlight covers and
   --  one note for each note. Bookmarks have no annotation.
   --  @param Value Local state.
   --  @return Annotations in mark order.
   function Markups (Value : Viewer_State.Snapshot) return Pdflib.Annotation_Copies.Markup_Vectors.Vector;
   --  Write the copy.
   --  @param Store Private directory to protect.
   --  @param Value Frozen state of the document.
   --  @param Source Original PDF path.
   --  @param Path User-selected output ending in .pdf.
   --  @param Replace Explicit overwrite approval.
   --  @param Permitted Session export authorization.
   --  @return Ready, Exists without approval, Refused (path, permission, encrypted or
   --  repaired document, no highlight or note, or a source that is no longer the same
   --  file) or Failed.
   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String;
      Replace, Permitted : Boolean) return Viewer_State.Outcome;
end Viewer_Copies;
