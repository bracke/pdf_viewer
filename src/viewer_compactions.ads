with Viewer_Files;
with Viewer_State;

--  Smaller copies of a document (pdflib SPECIFICATION D56): what nothing uses is left out, streams are
--  compressed again and, unless asked to keep them, pictures drawn finer than the resolution asked for are scaled
--  down to it. The source is never written; the new file goes through the same path checks as the other
--  exports.
package Viewer_Compactions is

   --  Writes a smaller copy of Source to Path.
   --  @param Store Private directory to protect.
   --  @param Value The document's state, for its fingerprint.
   --  @param Source The document's path.
   --  @param Path Where the copy goes.
   --  @param Fonts The standard font directory, for reading pages in full.
   --  @param Keep_Images Whether pictures keep every pixel.
   --  @param Replace Whether an existing file may be replaced.
   --  @param Resolution The pixels per inch pictures are scaled down to, unless kept.
   --  @param Quality The JPEG quality of pictures written as JPEG.
   --  @return Ready; Refused for an encrypted or repaired document; otherwise as for the other exports.
   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path, Fonts : String;
      Keep_Images, Replace : Boolean; Resolution : Positive := 150; Quality : Positive := 75)
      return Viewer_State.Outcome;

end Viewer_Compactions;
