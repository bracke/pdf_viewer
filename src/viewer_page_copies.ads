with Ada.Containers.Ordered_Maps;
with Ada.Containers.Ordered_Sets;
with Ada.Containers.Vectors;
with Pdflib.Page_Copies;
with Viewer_Stamp_Text;
with Viewer_Files;
with Viewer_Outline_Edits;
with Viewer_State;

--  New PDFs of a document's chosen pages, or of chosen pages of the document and another (pdflib SPECIFICATION
--  D47 and D48): reordered, left out, inserted and turned. The sources are never written; the new file goes
--  through the same path checks as the other exports.
package Viewer_Page_Copies is

   --  One entry of a page list: a page or a range of one source, turned or not.
   --  @field Source 1 for the open document, 2 for the other document of a merge.
   --  @field Low The first page.
   --  @field High The last page, below Low for a range read backwards, or 0 for "to the last page".
   --  @field Turn Clockwise quarter turns.
   --  @field Blank Whether the entry is one blank page instead, the other fields unused.
   type Page_Entry is record
      Source : Pdflib.Page_Copies.Source_Number := 1;
      Low : Positive := 1;
      High : Natural := 1;
      Turn : Pdflib.Page_Copies.Quarter_Turns := 0;
      Blank : Boolean := False;
   end record;

   --  The entries of a page list in order.
   package Entry_Vectors is new Ada.Containers.Vectors (Positive, Page_Entry);

   --  Reads a page list such as "3, 1-2@90, 2:1-, 9-7": pages and ranges in either direction, a range open at
   --  the end running to the last page, "2:" before an entry for the other document of a merge and "@90",
   --  "@180", "@270" or "@-90" after one to turn its pages clockwise, and "b" for a blank page the size of the
   --  page before it (pdflib SPECIFICATION D59); separated by commas or semicolons, spaces ignored.
   --  @param Text The list as typed.
   --  @param Count The open document's page count.
   --  @param Merging Whether entries of the other document are allowed.
   --  @param Entries Receives the entries; the open document's are within 1 .. Count.
   --  @return Whether the list reads as above.
   function Read (Text : String; Count : Positive; Merging : Boolean; Entries : out Entry_Vectors.Vector)
                  return Boolean;

   --  The pages Entries names, with open ends and the other document's pages filled in.
   --  @param Entries The entries.
   --  @param Count The open document's page count.
   --  @param Other_Count The other document's page count, or 0.
   --  @param Pages Receives the pages in order.
   --  @return Whether every page is in its document, none but blank pages repeats, and there are 1 to
   --  Pdflib.Page_Copies.Max_Pages of them.
   function Expand
     (Entries : Entry_Vectors.Vector; Count, Other_Count : Natural;
      Pages : out Pdflib.Page_Copies.Choice_Vectors.Vector) return Boolean;

   --  Reads a page list of the open document alone (Read, then Expand).
   --  @param Text The list as typed.
   --  @param Count The document's page count.
   --  @param Pages Receives the pages in order, all from the first source.
   --  @return Whether the list reads, every page is from 1 to Count, none repeats, and there are 1 to
   --  Pdflib.Page_Copies.Max_Pages of them.
   function Parse (Text : String; Count : Positive; Pages : out Pdflib.Page_Copies.Choice_Vectors.Vector)
                   return Boolean;

   --  The list naming every page in order.
   --  @param Count The document's page count.
   --  @return "1-Count", or "1" for one page.
   function All_Pages (Count : Positive) return String;

   --  A page list naming Pages, consecutive pages of one source turned alike written as one range.
   --  @param Pages The pages.
   --  @return The list, such as "3, 1-2@90, 2:1".
   function Image (Pages : Pdflib.Page_Copies.Choice_Vectors.Vector) return String;

   --  Physical page numbers, such as the pages left out of new PDFs.
   package Page_Sets is new Ada.Containers.Ordered_Sets (Positive);

   --  How many blank pages new PDFs put after a page of the open document, by that page, wherever it goes; 0 for
   --  before the first page.
   package Blank_Counts is new Ada.Containers.Ordered_Maps (Natural, Positive);

   --  The most blank pages after one page.
   Max_Blanks : constant := 100;

   --  The parts of a split, each a new PDF's pages.
   package Part_Vectors is new Ada.Containers.Vectors
     (Positive, Pdflib.Page_Copies.Choice_Vectors.Vector, Pdflib.Page_Copies.Choice_Vectors."=");

   --  The most parts one split may have.
   Max_Parts : constant := 1_000;

   --  Reads the page lists of a split, separated by "/", each read with Parse.
   --  @param Text The lists as typed, such as "1-3 / 4-, b".
   --  @param Count The document's page count.
   --  @param Parts Receives each part's pages.
   --  @return Whether there are 1 to Max_Parts lists and each reads.
   function Parse_Parts (Text : String; Count : Positive; Parts : out Part_Vectors.Vector) return Boolean;

   --  The split a document of Count pages proposes: two halves, or every page in one part for one page.
   --  @param Count The page count.
   --  @return The page lists, such as "1-5 / 6-10".
   function Halves (Count : Positive) return String;

   --  The path of part Index of a split into Path: "-Index" before its ".pdf".
   --  @param Path The path chosen, ending in .pdf.
   --  @param Index The part.
   --  @return The part's path, such as "book-2.pdf".
   function Part_Path (Path : String; Index : Positive) return String;

   --  The pages a new PDF proposes: Order when it holds all Count pages, otherwise every page in turn, less
   --  the pages of Left_Out.
   --  @param Order The pages in a dragged order, or empty.
   --  @param Count The document's page count.
   --  @param Left_Out The pages to leave out.
   --  @param Blanks Blank pages to put after pages, which stay where their page would be when it is left out.
   --  @return The pages kept, in their order, with the blank pages.
   function Kept
     (Order : Pdflib.Page_Copies.Choice_Vectors.Vector; Count : Natural; Left_Out : Page_Sets.Set;
      Blanks : Blank_Counts.Map := Blank_Counts.Empty_Map) return Pdflib.Page_Copies.Choice_Vectors.Vector;

   --  Crop boxes, one per page, as runs of following pages that share a box, in page order.
   --  @param Crops Cropped choices of the open document's pages, in any order, at most one a page.
   --  @return The runs.
   function Runs (Crops : Pdflib.Page_Copies.Choice_Vectors.Vector) return Viewer_State.Page_Crops.Vector;

   --  Crop runs as one cropped choice of each page, the reverse of Runs.
   --  @param Crops The runs.
   --  @return The choices, in page order.
   function Pages_Of (Crops : Viewer_State.Page_Crops.Vector) return Pdflib.Page_Copies.Choice_Vectors.Vector;

   --  Writes a new PDF to Path: Pages of Source when Other is empty, else the pages List names of Source and
   --  Other.
   --  @param Store Private directory the path may not be in.
   --  @param Value The source's state, for its fingerprint.
   --  @param Source The open document's path.
   --  @param Other The document to append, or "".
   --  @param Path The new file, ending in .pdf; it may be neither source.
   --  @param Pages The chosen pages of Source, used when Other is empty.
   --  @param List The page list of a merge, read with Merging; used when Other is not empty.
   --  @param Crops The crop boxes of pages of Source, by page; each applies where its page is chosen.
   --  @param Other_Crops The same for pages of Other.
   --  @param Outline The edited outline that replaces the documents' when Edited.
   --  @param Edited Whether the outline was edited.
   --  @param Replace Whether an existing file may be replaced.
   --  An encrypted source is opened with the password Viewer_Copies.Save_Key holds and the copy keeps its
   --  protection (Viewer_Copies.Open); a document to append that is encrypted is refused unless it opens with
   --  owner access, since its own protection would be lost.
   --  @return Ready when written; Exists when Path exists and Replace is False; Needs_Password for an
   --  encrypted source no held password opens; Refused for a source whose permissions do not allow assembling
   --  it, a changed or unsuitable source or path; Failed otherwise.
   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Other, Path : String;
      Pages : Pdflib.Page_Copies.Choice_Vectors.Vector; Replace : Boolean; List : String := "";
      Crops : Pdflib.Page_Copies.Choice_Vectors.Vector := Pdflib.Page_Copies.Choice_Vectors.Empty_Vector;
      Outline : Viewer_Outline_Edits.Item_Vectors.Vector := Viewer_Outline_Edits.Item_Vectors.Empty_Vector;
      Edited : Boolean := False;
      Other_Crops : Pdflib.Page_Copies.Choice_Vectors.Vector := Pdflib.Page_Copies.Choice_Vectors.Empty_Vector)
      return Viewer_State.Outcome;

   --  Rewrites Source itself as Pages of it, through a new file beside it that keeps its permission bits and
   --  then takes its place; no backup is kept. Pages left out are not in the new file. The marks and annotation
   --  changes of Value follow their pages into a state saved for the new file (Viewer_Page_Moves.Moved).
   --  @param Store The private directory the new file's state is saved in.
   --  @param Value The document's state; its fingerprint must still match Source.
   --  @param Source The open document's path, a regular file and not a link.
   --  @param Pages The pages to keep, in their new order, with their turns.
   --  @param Crops The crop boxes of pages, by page; each applies where its page is kept.
   --  @param Outline The edited outline that replaces the document's when Edited.
   --  @param Edited Whether the outline was edited.
   --  @return Ready when replaced; Refused for no pages, an encrypted, changed or unsuitable source; Failed
   --  otherwise, the source then unchanged. An encrypted source is refused because rewriting it would give it
   --  an owner password nobody knows.
   function Save_In_Place
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source : String;
      Pages, Crops : Pdflib.Page_Copies.Choice_Vectors.Vector; Outline : Viewer_Outline_Edits.Item_Vectors.Vector;
      Edited : Boolean) return Viewer_State.Outcome;

   --  Writes every page of Source to Path as a new document protected with the passwords Viewer_Copies.New_Key
   --  and Viewer_Copies.New_Owner_Key hold, or, with Remove, without a password. With a permissions password
   --  the copy may be printed, filled in, annotated and read aloud, not copied from, changed or assembled;
   --  without one, whoever opens it may do everything. An encrypted source needs owner access, as changing its
   --  protection does.
   --  @param Store Private directory the path may not be in.
   --  @param Value The source's state, for its fingerprint.
   --  @param Source The open document's path.
   --  @param Path The new file, ending in .pdf.
   --  @param Replace Whether an existing file may be replaced.
   --  @param Remove Write the copy without a password.
   --  @return Ready when written; Exists when Path exists and Replace is False; Needs_Password for an
   --  encrypted source no held password opens, the new passwords then held again; Refused without owner
   --  access to an encrypted source or without a new password; Failed otherwise.
   function Save_Protected
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String; Replace, Remove : Boolean)
      return Viewer_State.Outcome;

   --  Writes a copy of every page with text stamped on each: a header, a footer, page or Bates numbers, or a
   --  watermark across the page. Text in another script than Latin is laid out and drawn in Font
   --  (Viewer_Stamp_Text). The copy keeps an encrypted source's protection.
   --  @param Store Private directory the path may not be in.
   --  @param Value The source's state, for its fingerprint.
   --  @param Source The open document's path.
   --  @param Path The new file, ending in .pdf.
   --  @param Stamp The text and where it goes, as pdflib takes it.
   --  @param Replace Whether an existing file may be replaced.
   --  @param Fonts TrueType fonts for text Helvetica cannot draw, the first that has every character used;
   --  none to refuse such text.
   --  @return Ready when written; Exists when Path exists and Replace is False; Needs_Password for an
   --  encrypted source no held password opens; Refused for text the font cannot draw or a document whose
   --  permissions forbid changes; Failed otherwise.
   function Save_Stamped
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String;
      Stamp : Pdflib.Page_Copies.Stamping; Replace : Boolean;
      Fonts : Viewer_Stamp_Text.Font_Lists.Vector := Viewer_Stamp_Text.Font_Lists.Empty_Vector)
      return Viewer_State.Outcome;

   --  Writes each part of a split to its own new PDF, Part_Path (Path, I) for part I, in order; a part is
   --  written only once every part's path has passed the checks, and the parts before a failed one stay.
   --  @param Store Private directory the paths may not be in.
   --  @param Value The source's state, for its fingerprint.
   --  @param Source The open document's path.
   --  @param Path The path chosen, ending in .pdf.
   --  @param Parts The parts' pages.
   --  @param Replace Whether existing files at the parts' paths may be replaced.
   --  @param Crops The crop boxes of pages, by page; each applies where its page is chosen.
   --  @return Ready when every part was written; Exists when a part's path is taken and Replace is False;
   --  Refused or Failed otherwise.
   function Split
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String;
      Parts : Part_Vectors.Vector; Replace : Boolean; Crops : Pdflib.Page_Copies.Choice_Vectors.Vector)
      return Viewer_State.Outcome;

end Viewer_Page_Copies;
