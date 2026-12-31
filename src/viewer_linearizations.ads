with Pdflib.Annotation_Copies;
with Viewer_Files;
with Viewer_State;
--  Copies of a document laid out for fast web view (pdflib SPECIFICATION D74 and D75): the marks and filled-in
--  fields are written into the document first, then the whole document is linearized, so that a browser fetching
--  it can show the first page before the rest has arrived. A protected document stays protected. The new file goes
--  through the same path checks as the other exports; the source is never written.
package Viewer_Linearizations is
   --  Writes a linearized copy of Source to Path.
   --  @param Store Private directory to protect.
   --  @param Value The document's state: its fingerprint, and the marks and annotation changes to keep.
   --  @param Source The document's path.
   --  @param Path Where the copy goes.
   --  @param Fonts The standard font directory, for the marks' text.
   --  @param Fills Field values entered in the tab.
   --  @param Replace Whether an existing file may be replaced.
   --  @return Ready; Needs_Password for an encrypted document whose password is not held; otherwise as for the
   --  other exports. A copy of an encrypted document opens with the password it opened with.
   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path, Fonts : String;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector; Replace : Boolean) return Viewer_State.Outcome;
end Viewer_Linearizations;
