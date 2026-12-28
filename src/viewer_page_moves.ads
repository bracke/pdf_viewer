with Pdflib.Geometry;
with Pdflib.Page_Copies;
with Viewer_State;

--  @summary The marks of a document whose pages were rewritten in place, moved to their new pages.
--  @description When "Save page changes into this PDF" rewrites a file with its pages in a new order, turned,
--  cropped or left out, the tab's marks and annotation changes follow their pages: each moves to its page's new
--  number and, through the page's default user space, which the rewrite does not change, to where it now shows
--  on the turned or cropped page. Those on pages left out are dropped. Field values, kept by name, stay.
package Viewer_Page_Moves is

   --  One transform per page.
   type Spaces is array (Positive range <>) of Pdflib.Geometry.Matrix;

   --  The state of the rewritten file.
   --  @param Value The state of the file before the rewrite.
   --  @param Pages The pages kept, in their new order; each old page at most once.
   --  @param Old_Out Each old page's From_Canonical, by old page number.
   --  @param New_In Each new page's To_Canonical, by new page number.
   --  @param Digest The rewritten file's fingerprint.
   --  @return Value with its marks and changes on the new pages, those on pages left out dropped, its crops,
   --  history and place cleared, and Digest and the new page count.
   function Moved
     (Value : Viewer_State.Snapshot; Pages : Pdflib.Page_Copies.Choice_Vectors.Vector; Old_Out, New_In : Spaces;
      Digest : String) return Viewer_State.Snapshot
   with Pre => Digest'Length = Value.Digest'Length and then New_In'First = 1
     and then New_In'Last = Natural (Pages.Length) and then Old_Out'First = 1;

end Viewer_Page_Moves;
