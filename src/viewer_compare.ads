with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Pdflib.Documents;
with Pdflib.Geometry;
with Viewer_Sessions;
with Viewer_State;
with Viewer_Text;
--  Comparing the open document with another version of it, word by word. Both files are only read: their words
--  are extracted page by page, the two word sequences are diffed, and each run of differing words becomes one
--  change, located in the open document so the viewer can list it and tint its words on the page.
package Viewer_Compare is
   --  The most words read from either document; a longer one is refused.
   Most_Words : constant := 500_000;
   --  The most changes kept; a comparison that finds more stops there and says so.
   Most_Changes : constant := 4_000;
   --  The most bytes of text kept for each side of a change.
   Most_Shown : constant := 160;
   --  The most boxes kept for one change.
   Most_Boxes : constant := 64;

   --  One word of a document.
   --  @field Page Its page.
   --  @field Box Its bounds in page space.
   --  @field Text Its text in UTF-8, without surrounding white space.
   type Word is record
      Page : Positive := 1;
      Box : Pdflib.Geometry.Rectangle := ((0.0, 0.0), (0.0, 0.0));
      Text : Ada.Strings.Unbounded.Unbounded_String;
   end record;
   --  A document's words in reading order, page after page.
   package Word_Vectors is new Ada.Containers.Vectors (Positive, Word);

   --  One run of differing words: Old_First .. Old_Last of the other document stand where New_First .. New_Last
   --  of the open document do. An empty side has its Last one below its First, First being the word that follows.
   type Hunk is record
      Old_First, New_First : Positive := 1;
      Old_Last, New_Last : Natural := 0;
   end record;
   --  The hunks of a comparison in document order.
   package Hunk_Vectors is new Ada.Containers.Vectors (Positive, Hunk);

   --  What a change does to the other document.
   --  @enum Added Words only the open document has.
   --  @enum Removed Words only the other document has.
   --  @enum Changed Words the open document has in place of others.
   type Change_Kind is (Added, Removed, Changed);
   --  One change as the viewer shows it.
   --  @field Kind What it does.
   --  @field Page Its page in the open document.
   --  @field Other_Page Its page in the other document.
   --  @field Before The other document's words, shortened to Most_Shown bytes.
   --  @field After The open document's words, shortened likewise.
   --  @field Boxes Where it is in the open document: its words, or a thin bar where removed words stood.
   type Change is record
      Kind : Change_Kind := Changed;
      Page, Other_Page : Positive := 1;
      Before, After : Ada.Strings.Unbounded.Unbounded_String;
      Boxes : Viewer_Text.Regions.Vector;
   end record;
   --  The changes of a comparison in document order.
   package Change_Vectors is new Ada.Containers.Vectors (Positive, Change);

   --  The runs of words that differ between two word sequences, compared by their text: common starts and ends
   --  are skipped, short stretches get an exact longest common subsequence, and long ones are split at words
   --  found exactly once in each (patience diff) before that.
   --  @param Old_Words The other document's words.
   --  @param New_Words The open document's words.
   --  @param Complete Set False when Most_Changes were found before the end.
   --  @return The hunks in order, at most Most_Changes.
   function Diff (Old_Words, New_Words : Word_Vectors.Vector; Complete : out Boolean) return Hunk_Vectors.Vector;

   --  The changes the hunks make, with their pages, text and boxes.
   --  @param Old_Words The other document's words.
   --  @param New_Words The open document's words.
   --  @param Hunks From Diff.
   --  @return One change a hunk.
   function Describe (Old_Words, New_Words : Word_Vectors.Vector; Hunks : Hunk_Vectors.Vector)
                      return Change_Vectors.Vector;

   --  The words of every page, without annotations' text or hidden text.
   --  @param Doc An open document.
   --  @param Words Receives them.
   --  @param Complete Set False when a page's text could be read only in part or not at all.
   --  @return False when the document has more than Most_Words words.
   function Read_Words (Doc : Pdflib.Documents.Document; Words : out Word_Vectors.Vector; Complete : out Boolean)
                        return Boolean;

   --  Compare the open document's file with another PDF. Neither file is written.
   --  @param Source The open document's path, checked against Digest.
   --  @param Digest The open document's fingerprint.
   --  @param Repair Whether the open document was opened with repair.
   --  @param Other The other PDF's path.
   --  @param Changes Receives the changes.
   --  @param Complete Set False when some text could not be read or Most_Changes were reached.
   --  @return Ready; Refused when either file is not a PDF the viewer can read without a password, has more
   --  than Most_Words words, or the source no longer matches Digest; Failed otherwise.
   function Compare
     (Source : String; Digest : Viewer_Sessions.Fingerprint; Repair : Boolean; Other : String;
      Changes : out Change_Vectors.Vector; Complete : out Boolean) return Viewer_State.Outcome;
end Viewer_Compare;
