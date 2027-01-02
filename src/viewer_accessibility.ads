with Ada.Strings.Unbounded;
with Pdflib.Accessibility;
with Pdflib.Annotation_Copies;
with Viewer_Files;
with Viewer_Sessions;
with Viewer_State;
--  The accessibility check and fixes (pdflib SPECIFICATION D79 and D82): the document as it was opened checked
--  against the rules of PDF/UA-1 that pdflib can judge from the file, each problem named with its first page; and
--  a copy with the language, the title, the title shown and alternative text for the pictures and formulas the
--  user describes, written after the document's own bytes with the marks and filled-in fields. A protected
--  document is checked and copied as it was decrypted, and the copy keeps its protection.
package Viewer_Accessibility is
   --  Checks the document against the rules of PDF/UA-1 pdflib knows.
   --  @param Source The document's path.
   --  @param Digest The document's fingerprint.
   --  @param Repair Whether the document opened repaired.
   --  @param Findings Receives each problem with its count and first page.
   --  @return Ready when checked; Needs_Password for an encrypted document whose password is not held; Refused for
   --  one pdflib cannot check; Failed otherwise.
   function Check
     (Source : String; Digest : Viewer_Sessions.Fingerprint; Repair : Boolean;
      Findings : out Pdflib.Accessibility.Report) return Viewer_State.Outcome;

   --  A document's properties, as the document information names them, UTF-8; empty where it has none.
   --  @field Title The title.
   --  @field Author The author.
   --  @field Subject The subject.
   --  @field Keywords The keywords.
   type Properties is record
      Title, Author, Subject, Keywords : Ada.Strings.Unbounded.Unbounded_String;
   end record;

   --  The pictures and formulas a copy can describe, those without alternative text, and the document's properties.
   --  @param Source The document's path.
   --  @param Digest The document's fingerprint.
   --  @param Repair Whether the document opened repaired.
   --  @param Found Receives them in the order of the structure tree.
   --  @param Known Receives the properties.
   --  @return As for Check.
   function Figures
     (Source : String; Digest : Viewer_Sessions.Fingerprint; Repair : Boolean;
      Found : out Pdflib.Accessibility.Figure_Vectors.Vector;
      Known : out Properties) return Viewer_State.Outcome;

   --  Whether pdflib takes a document language: letters, digits and single hyphens, starting with a letter.
   --  @param Tag The language tag typed, such as en-GB.
   --  @return Whether it is one.
   function Valid_Language (Tag : String) return Boolean;

   --  Saves a copy with the fixes, the marks and the filled-in fields.
   --  @param Store The private store, which no copy may be written into.
   --  @param Value The document's state: its marks, and its fingerprint and repair.
   --  @param Source The document's path.
   --  @param Path The new file.
   --  @param Fills The filled-in fields.
   --  @param Replace Whether an existing file at Path may be replaced.
   --  @param Fixes The language, title and alternative texts.
   --  @return Ready when written; Exists for a file there without Replace, Refused for a path it may not write;
   --  Needs_Password as for Check; Refused for fixes or a document pdflib does not take; Failed otherwise.
   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector; Replace : Boolean;
      Fixes : Pdflib.Annotation_Copies.Document_Fixes) return Viewer_State.Outcome;
end Viewer_Accessibility;
