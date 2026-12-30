with Viewer_Files;
with Viewer_State;

--  Comments exchanged with other PDF readers: the tab's marks written to an XFDF or FDF file, and such a file's
--  annotations read back as marks. Both run on the writer task.
package Viewer_Exchange is

   --  The largest comments file read.
   Largest_File : constant := 16 * 1_048_576;

   --  Writes the document's own annotations, as the tab changed them, and the marks with an annotation
   --  (highlights, notes and drawings) to Path: FDF when it ends in .fdf, else XFDF, which it must then end in.
   --  @param Store Private directory the path may not be in.
   --  @param Value The document's state.
   --  @param Source The open document's path, for its pages and their size.
   --  @param Path The file chosen, ending in .xfdf or .fdf.
   --  @param Replace Whether an existing file may be replaced.
   --  @return Ready when written; Exists when Path exists and Replace is False; Needs_Password for an
   --  encrypted source no held password opens; Refused for another ending, no annotation or mark to write, a
   --  document whose annotations cannot be read or a source that is no longer the same file; Failed otherwise.
   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String; Replace : Boolean)
      return Viewer_State.Outcome;

   --  Reads the annotations of an XFDF or FDF file as marks for the document.
   --  @param Value The document's state.
   --  @param Source The open document's path.
   --  @param Path The comments file, a regular file of at most Largest_File bytes.
   --  @param Found Receives the marks, at most as many as a document keeps.
   --  @param Skipped Receives how many annotations had no mark to become: other kinds, other pages, or past
   --  the limit.
   --  @return Ready when read; Needs_Password as for Save; Refused for a file that is not a comments file
   --  pdflib reads; Failed otherwise.
   function Load
     (Value : Viewer_State.Snapshot; Source, Path : String; Found : out Viewer_State.Marks.Vector;
      Skipped : out Natural) return Viewer_State.Outcome;

end Viewer_Exchange;
