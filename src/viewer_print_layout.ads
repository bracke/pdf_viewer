with Ada.Containers.Vectors;
with Hostkit.Printing;

--  Where pages go on printed sheets: the paper's size, a sheet's grid when several pages share
--  it, whether the sheet lies on its side, each page's box on it, and the order of pages over
--  the sides of the sheets, booklets folded down the middle included. The print dialog's
--  preview and the sheets the viewer puts together itself both use it, so what the preview
--  shows is what is printed. Pure: it draws nothing and starts nothing.
package Viewer_Print_Layout is
   --  Most pages on one side of a sheet.
   Most_Per_Sheet : constant := 16;

   --  The counts the print dialog offers.
   Per_Sheet_Choices : constant array (1 .. 6) of Positive := [1, 2, 4, 6, 9, 16];

   --  A width and a height in points.
   --  @field Width Points across.
   --  @field Height Points down.
   type Size is record
      Width, Height : Long_Float := 0.0;
   end record;

   --  A box on a sheet in points, from its top left corner.
   --  @field X Left edge.
   --  @field Y Top edge.
   --  @field Width Points across.
   --  @field Height Points down.
   type Box is record
      X, Y, Width, Height : Long_Float := 0.0;
   end record;

   --  How a sheet is cut into equal cells.
   --  @field Columns Cells across.
   --  @field Rows Cells down.
   type Grid is record
      Columns, Rows : Positive := 1;
   end record;

   --  The paper in portrait. The printer's own paper is not known here, so it is taken to be A4.
   --  @param Paper The paper.
   --  @return Its size in points.
   function Paper_Points (Paper : Hostkit.Printing.Paper_Size) return Size;

   --  The grid of Count cells on Sheet in which Page is drawn largest; of equal ones the one with
   --  fewer columns.
   --  @param Count Pages on the sheet.
   --  @param Sheet The sheet.
   --  @param Page A page.
   --  @return The grid.
   function Best_Grid (Count : Positive; Sheet, Page : Size) return Grid;

   --  How much Page is scaled to fit a cell of Best_Grid.
   --  @param Count Pages on the sheet.
   --  @param Sheet The sheet.
   --  @param Page A page.
   --  @return The scale; 0.0 for a page or sheet without area.
   function Fit_Scale (Count : Positive; Sheet, Page : Size) return Long_Float;

   --  Whether the sheet lies on its side: as asked, a booklet always, and otherwise when that
   --  draws the first page clearly larger.
   --  @param Orientation What the user chose; Printer_Orientation decides from the pages.
   --  @param Count Pages on one side of a sheet.
   --  @param Booklet Whether a booklet is printed.
   --  @param Paper The paper in portrait.
   --  @param Page The first page.
   --  @return True for landscape.
   function Lies_Landscape
     (Orientation : Hostkit.Printing.Paper_Orientation; Count : Positive; Booklet : Boolean; Paper, Page : Size)
      return Boolean;

   --  The sheet as it lies.
   --  @param Paper The paper in portrait.
   --  @param Landscape Whether it lies on its side.
   --  @return Paper, its sides swapped when Landscape.
   function Turned (Paper : Size; Landscape : Boolean) return Size;

   --  Where one page goes: centred in its cell, scaled to fit, or at its own size when Actual
   --  and the page is alone on the sheet, a larger one then cut at the sheet's edges.
   --  @param Sheet The sheet as it lies.
   --  @param Layout The grid.
   --  @param Slot The cell, counted along rows from the top left.
   --  @param Page The page.
   --  @param Actual Print at the page's own size.
   --  @return The page's box; a page without area gets an empty box in its cell's centre.
   function Place (Sheet : Size; Layout : Grid; Slot : Positive; Page : Size; Actual : Boolean) return Box
     with Pre => Slot <= Layout.Columns * Layout.Rows;

   --  Each cell's page on one side of a sheet: a position in the job's page list, or 0 for none.
   type Side is array (1 .. Most_Per_Sheet) of Natural;

   --  The sides of a job's sheets, in printing order.
   package Side_Vectors is new Ada.Containers.Vectors (Positive, Side);

   --  The sides a job prints. Without a booklet, Per_Sheet pages after each other fill a side and
   --  the last side may be short. A booklet has two pages a side, padded with empty ones to a
   --  multiple of four, ordered so the sheets printed on both sides, turned on the short edge,
   --  folded and stacked read in order.
   --  @param Count Pages in the job.
   --  @param Per_Sheet Pages on a side; a booklet always has 2.
   --  @param Booklet Whether a booklet is printed.
   --  @return The sides; none for no pages.
   function Sides (Count : Natural; Per_Sheet : Positive; Booklet : Boolean) return Side_Vectors.Vector
     with Pre => Per_Sheet <= Most_Per_Sheet;
end Viewer_Print_Layout;
