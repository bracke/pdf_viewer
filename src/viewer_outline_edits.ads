with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Pdflib.Page_Copies;
with Viewer_Details;

--  An outline edited in a tab: entries added, renamed and removed, kept until the tab closes and written into new
--  PDFs of pages in place of the document's (pdflib SPECIFICATION D49). The document is never changed.
package Viewer_Outline_Edits is

   --  The most entries an edited outline keeps.
   Max_Entries : constant := 10_000;

   --  One entry.
   --  @field Title Its title, UTF-8.
   --  @field Level Its depth, 1 at the top.
   --  @field Page The page it goes to, or 0.
   type Item is record
      Title : Ada.Strings.Unbounded.Unbounded_String;
      Level : Positive := 1;
      Page  : Natural := 0;
   end record;

   --  An outline in document order.
   package Item_Vectors is new Ada.Containers.Vectors (Positive, Item);

   --  The outline of a details panel: its outline rows in order.
   --  @param Rows The panel's rows.
   --  @return The entries, at most Max_Entries.
   function From_Rows (Rows : Viewer_Details.Rows.Vector) return Item_Vectors.Vector;

   --  The number of outline rows of a details panel.
   --  @param Rows The panel's rows.
   --  @return The count.
   function Count (Rows : Viewer_Details.Rows.Vector) return Natural;

   --  Adds an entry after entry After, at its level, or at the end at the top level when After is 0.
   --  @param List The outline.
   --  @param After The entry the new one follows, or 0.
   --  @param Title Its title, UTF-8.
   --  @param Page Its page.
   --  @return The new entry's index, or 0 when the outline is full or the title empty.
   function Add (List : in out Item_Vectors.Vector; After : Natural; Title : String; Page : Positive)
                 return Natural;

   --  Gives entry Index a new title.
   --  @param List The outline.
   --  @param Index The entry.
   --  @param Title Its title, UTF-8; an empty title leaves it unchanged.
   procedure Rename (List : in out Item_Vectors.Vector; Index : Positive; Title : String)
   with Pre => Index <= List.Last_Index;

   --  Removes entry Index and the entries below it.
   --  @param List The outline.
   --  @param Index The entry.
   procedure Remove (List : in out Item_Vectors.Vector; Index : Positive)
   with Pre => Index <= List.Last_Index;

   --  Puts the outline into a panel in place of its outline rows.
   --  @param List The outline.
   --  @param Rows The panel's rows.
   procedure Show (List : Item_Vectors.Vector; Rows : in out Viewer_Details.Rows.Vector);

   --  The outline of a new PDF of Pages: each entry goes to the position of its page among the pages of the open
   --  document, or nowhere when its page is left out.
   --  @param List The outline.
   --  @param Pages The new PDF's pages.
   --  @return The outline for pdflib, titles cut to Pdflib.Page_Copies.Max_Title characters.
   function For_Copy (List : Item_Vectors.Vector; Pages : Pdflib.Page_Copies.Choice_Vectors.Vector)
                      return Pdflib.Page_Copies.Outline_Vectors.Vector;

end Viewer_Outline_Edits;
