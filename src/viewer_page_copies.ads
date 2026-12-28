with Ada.Containers.Ordered_Sets;
with Ada.Containers.Vectors;
with Pdflib.Page_Copies;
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
   type Page_Entry is record
      Source : Pdflib.Page_Copies.Source_Number := 1;
      Low : Positive := 1;
      High : Natural := 1;
      Turn : Pdflib.Page_Copies.Quarter_Turns := 0;
   end record;

   --  The entries of a page list in order.
   package Entry_Vectors is new Ada.Containers.Vectors (Positive, Page_Entry);

   --  Reads a page list such as "3, 1-2@90, 2:1-, 9-7": pages and ranges in either direction, a range open at
   --  the end running to the last page, "2:" before an entry for the other document of a merge and "@90",
   --  "@180", "@270" or "@-90" after one to turn its pages clockwise; separated by commas or semicolons, spaces
   --  ignored.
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
   --  @return Whether every page is in its document, none repeats, and there are 1 to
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

   --  The pages a new PDF proposes: Order when it holds all Count pages, otherwise every page in turn, less
   --  the pages of Left_Out.
   --  @param Order The pages in a dragged order, or empty.
   --  @param Count The document's page count.
   --  @param Left_Out The pages to leave out.
   --  @return The pages kept, in their order.
   function Kept (Order : Pdflib.Page_Copies.Choice_Vectors.Vector; Count : Natural; Left_Out : Page_Sets.Set)
                  return Pdflib.Page_Copies.Choice_Vectors.Vector;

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
   --  @return Ready when written; Exists when Path exists and Replace is False; Refused for an encrypted,
   --  changed or unsuitable source or path; Failed otherwise.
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
   --  otherwise, the source then unchanged.
   function Save_In_Place
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source : String;
      Pages, Crops : Pdflib.Page_Copies.Choice_Vectors.Vector; Outline : Viewer_Outline_Edits.Item_Vectors.Vector;
      Edited : Boolean) return Viewer_State.Outcome;

end Viewer_Page_Copies;
