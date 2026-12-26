with Imagelib;
with Pdflib.Documents;
with Pdflib.Page_Copies;
with Viewer_Print_Layout;

--  One side of a printed sheet as a picture: the pages Viewer_Print_Layout puts on it, each
--  drawn at the resolution its box needs, on white. The viewer prints such sheets where the
--  printer cannot be told the layout: on Windows, and for booklets.
package Viewer_Print_Sheets is
   --  Most pixels of one sheet (64 Mpx: 256 MiB as RGBA), as Hostkit.Printing takes.
   Most_Pixels : constant := 64 * 1_024 * 1_024;

   --  A page's size as it is drawn, turned by its /Rotate.
   --  @param Doc The document.
   --  @param Page Page number.
   --  @return Its size in points; zero when it cannot be read.
   function Page_Size (Doc : Pdflib.Documents.Document; Page : Positive) return Viewer_Print_Layout.Size
     with Pre => Doc.Is_Open;

   --  The resolution a sheet is put together at: Wanted, lowered so it fits Most_Pixels.
   --  @param Sheet The sheet as it lies.
   --  @param Wanted The resolution asked for.
   --  @return Dots per inch; 0.0 for a sheet without area.
   function Dots_For (Sheet : Viewer_Print_Layout.Size; Wanted : Long_Float) return Long_Float;

   --  Put one side together.
   --  @param Doc The document.
   --  @param Pages The job's pages, which Item's positions count.
   --  @param Item Each cell's page.
   --  @param Layout The grid.
   --  @param Sheet The sheet as it lies.
   --  @param Dots Its resolution, from Dots_For.
   --  @param Actual Print a page alone on its sheet at its own size.
   --  @param Picture Receives the side as opaque RGBA.
   --  @param Ok Whether every page drew.
   procedure Compose
     (Doc : Pdflib.Documents.Document; Pages : Pdflib.Page_Copies.Choice_Vectors.Vector;
      Item : Viewer_Print_Layout.Side; Layout : Viewer_Print_Layout.Grid; Sheet : Viewer_Print_Layout.Size;
      Dots : Long_Float; Actual : Boolean; Picture : out Imagelib.Image; Ok : out Boolean)
     with Pre => Doc.Is_Open;
end Viewer_Print_Sheets;
