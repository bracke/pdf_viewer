with Viewer_Sessions;
with Viewer_State;

--  Media made ready to play: the embedded bytes read from the document and decoded only as far
--  as playing needs, on a worker.
package Viewer_Media.Preparing is

   --  Read one entry's embedded data from the source and make it ready to play: video through
   --  videolib, with its first sound track decoded, sound through audiolib, and a Sound
   --  annotation's samples as they are described.
   --  @param Source Original PDF path.
   --  @param Digest The document's fingerprint; a changed file is refused.
   --  @param Repair Open with repair, as the document was.
   --  @param Item The entry.
   --  @param Result The playable media, when Ready.
   --  @return Ready; Refused (not embedded, more than Most_Bytes, a format neither library plays,
   --  compressed Sound samples, or the file changed) or Failed.
   function Prepare
     (Source : String; Digest : Viewer_Sessions.Fingerprint; Repair : Boolean; Item : Summary;
      Result : out Prepared) return Viewer_State.Outcome;

end Viewer_Media.Preparing;
