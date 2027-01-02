with Pdflib.Annotation_Copies;
with Pdflib.Archival_Copies;
with Viewer_Files;
with Viewer_Sessions;
with Viewer_State;
--  PDF/A checks and copies (pdflib SPECIFICATION D76 to D78, D80 and D81): a check of the document as it was
--  opened, naming each problem pdflib finds, and a copy that meets the rules, the marks and filled-in fields written
--  in first. A protected document is checked and copied as it was decrypted, so the copy is in the clear, as PDF/A
--  asks. The new file goes through the same path checks as the other exports; the source is never written.
package Viewer_Archival is
   --  The levels in the order the settings number and list them.
   Levels : constant array (1 .. 8) of Pdflib.Archival_Copies.Level :=
     [Pdflib.Archival_Copies.A_1A, Pdflib.Archival_Copies.A_1B, Pdflib.Archival_Copies.A_2A,
      Pdflib.Archival_Copies.A_2B, Pdflib.Archival_Copies.A_2U, Pdflib.Archival_Copies.A_3A,
      Pdflib.Archival_Copies.A_3B, Pdflib.Archival_Copies.A_3U];
   --  The PDF/A level of a number, as the settings hold it.
   --  @param Number 1 to 8; any other number gives PDF/A-2b.
   --  @return PDF/A-1a, -1b, -2a, -2b, -2u, -3a, -3b or -3u.
   function Level_Of (Number : Positive) return Pdflib.Archival_Copies.Level is
     (if Number in Levels'Range then Levels (Number) else Pdflib.Archival_Copies.A_2B);
   --  The name of a level, as the interface shows it.
   --  @param Part A level.
   --  @return PDF/A-1a, PDF/A-1b, PDF/A-2a, PDF/A-2b, PDF/A-2u, PDF/A-3a, PDF/A-3b or PDF/A-3u.
   function Name_Of (Part : Pdflib.Archival_Copies.Level) return String is
     ("PDF/A-" & (case Part is when Pdflib.Archival_Copies.A_1B => "1b", when Pdflib.Archival_Copies.A_2B => "2b",
                                 when Pdflib.Archival_Copies.A_2U => "2u", when Pdflib.Archival_Copies.A_3B => "3b",
                                 when Pdflib.Archival_Copies.A_3U => "3u", when Pdflib.Archival_Copies.A_2A => "2a",
                                 when Pdflib.Archival_Copies.A_3A => "3a", when Pdflib.Archival_Copies.A_1A => "1a"));
   --  Checks the document against the rules pdflib knows for a PDF/A level.
   --  @param Source The document's path.
   --  @param Digest The document's fingerprint.
   --  @param Repair Whether the document opened repaired.
   --  @param Fonts The standard font directory, which decides whether a missing standard font can be embedded.
   --  @param Findings Receives each problem with its count and first page.
   --  @param Part The level checked against.
   --  @return Ready when checked; Needs_Password for an encrypted document whose password is not held; Refused for
   --  one pdflib cannot check; Failed otherwise.
   function Check
     (Source : String; Digest : Viewer_Sessions.Fingerprint; Repair : Boolean; Fonts : String;
      Findings : out Pdflib.Archival_Copies.Report; Part : Pdflib.Archival_Copies.Level) return Viewer_State.Outcome;
   --  Writes a PDF/A copy of Source to Path.
   --  @param Store Private directory to protect.
   --  @param Value The document's state: its fingerprint, and the marks and annotation changes to keep.
   --  @param Source The document's path.
   --  @param Path Where the copy goes.
   --  @param Fonts The standard font directory, for the marks' text and the fonts the copy embeds.
   --  @param Fills Field values entered in the tab.
   --  @param Replace Whether an existing file may be replaced.
   --  @param Findings Receives what was found, and so why a copy was refused.
   --  @param Part The level of the copy.
   --  @return Ready; Refused when a problem cannot be fixed; otherwise as for the other exports.
   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path, Fonts : String;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector; Replace : Boolean;
      Findings : out Pdflib.Archival_Copies.Report; Part : Pdflib.Archival_Copies.Level) return Viewer_State.Outcome;
end Viewer_Archival;
