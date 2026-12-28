with Pdflib.Page_Copies.Redactions;
with Viewer_Files;
with Viewer_State;

--  Redacted copies of a document (pdflib SPECIFICATION D55): what lies under the areas the user marked is
--  removed from a new PDF, not only covered, and each area is painted black. The source is never written; the
--  new file goes through the same path checks as the other exports.
package Viewer_Redactions is

   --  Writes a redacted copy of Source to Path.
   --  @param Store Private directory to protect.
   --  @param Value The document's state, for its fingerprint.
   --  @param Source The document's path.
   --  @param Path Where the copy goes.
   --  @param Fonts The standard font directory, for measuring glyphs.
   --  @param Areas What to redact, in canonical page space.
   --  @param Replace Whether an existing file may be replaced.
   --  @return Ready; Refused for no areas, an encrypted or repaired document or a page whose content cannot be
   --  read in full; otherwise as for the other exports.
   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path, Fonts : String;
      Areas : Pdflib.Page_Copies.Redactions.Area_Vectors.Vector; Replace : Boolean) return Viewer_State.Outcome;

end Viewer_Redactions;
