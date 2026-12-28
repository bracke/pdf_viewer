with Pdflib.Annotation_Copies;
with Viewer_Files;
with Viewer_State;

--  @summary
--  Signed copies of a document (user decision 2026-12-28).
--
--  @description
--  Writes a new PDF of the document, with the tab's marks, values and
--  annotation changes, signed with the key of a PKCS#12 file through
--  pdflib's signed copies (SPECIFICATION D57). The key file's password is
--  taken from Viewer_Copies.Save_Key for this one signature and wiped; it is
--  never stored. The source is never changed.
package Viewer_Signing is

   --  At most this many bytes of key file are read.
   Largest_Key_File : constant := 1_048_576;

   --  Sign a copy of Source into Path with the key in Key_File.
   --  @param Store The private data directory.
   --  @param Value The document's state.
   --  @param Source Original PDF path.
   --  @param Key_File The PKCS#12 file (.p12 or .pfx).
   --  @param Path Where to write.
   --  @param Replace Replace an existing Path.
   --  @param Fills Field values entered in the tab.
   --  @return Ready; Exists when Path exists and Replace is not set; Needs_Password when no password is held for
   --  the key file; Refused for an encrypted document, a key file that cannot be read, does not open with the
   --  password or holds no usable key, or a source that changed; Failed when writing fails.
   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Key_File, Path : String;
      Replace : Boolean; Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector) return Viewer_State.Outcome;

end Viewer_Signing;
