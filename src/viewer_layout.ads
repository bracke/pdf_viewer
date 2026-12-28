with Ada.Containers.Vectors;
with Pdflib.Geometry;
with Pdflib.Pages;
with Pdflib.Rendering;

--  Canonical page coordinates to framebuffer pixels and continuous layout.
package Viewer_Layout is
   --  Logical zoom multiplier at 96 logical pixels per inch.
   subtype Zoom is Long_Float range 0.1 .. 8.0;
   --  Physical pixels per logical UI pixel.
   subtype Density is Long_Float range 0.125 .. 16.0;
   --  Additional clockwise rotation after the PDF's own rotation.
   subtype Rotation is Pdflib.Pages.Page_Rotation;
   --  Page presentation including the inverse used by hit testing.
   --  @field Device Canonical to full page framebuffer pixels.
   --  @field Back Device to canonical.
   --  @field Width Rounded outward device extent.
   --  @field Height Rounded outward device extent.
   --  @field Origin Top left on the framebuffer after scrolling.
   --  @field Turn Additional clockwise degrees.
   type Placement is record
      Device, Back : Pdflib.Geometry.Matrix := Pdflib.Geometry.Identity;
      Width, Height : Natural := 0;
      Origin : Pdflib.Geometry.Point;
      Turn : Rotation := 0;
   end record;
   --  Build one validated page mapping.
   --  @param Page Validated pdflib page.
   --  @param Factor Logical zoom.
   --  @param Scale Display density.
   --  @param Turn Additional rotation.
   --  @param Item Mapping on success.
   --  @param Result Limit or geometry failure when no tile can be represented.
   procedure Place
     (Page : Pdflib.Pages.Page_Descriptor; Factor : Zoom; Scale : Density; Turn : Rotation;
      Item : out Placement; Result : out Pdflib.Status);
   --  Fit within a logical viewport, clamped to zoom policy.
   --  @param Page Valid page with positive extents.
   --  @param Turn Additional rotation.
   --  @param Width Logical viewport width.
   --  @param Height Logical viewport height.
   --  @param Width_Only Ignore vertical extent.
   --  @return Fit multiplier.
   function Fit
     (Page : Pdflib.Pages.Page_Descriptor; Turn : Rotation; Width, Height : Positive;
      Width_Only : Boolean := False) return Zoom
     with Pre => Page.Width > 0.0 and then Page.Height > 0.0;
   --  Map a canonical point into the framebuffer.
   --  @param Item Page placement.
   --  @param Value Canonical point.
   --  @return Framebuffer point.
   function Forward (Item : Placement; Value : Pdflib.Geometry.Point) return Pdflib.Geometry.Point;
   --  Map framebuffer coordinates to canonical coordinates.
   --  @param Item Page placement.
   --  @param Value Framebuffer point.
   --  @return Canonical point.
   function Inverse (Item : Placement; Value : Pdflib.Geometry.Point) return Pdflib.Geometry.Point;
   --  Position the page so a chosen point stays under the cursor.
   --  @param Item New placement.
   --  @param Canonical Anchor before changing view.
   --  @param Target Desired framebuffer position.
   procedure Anchor (Item : in out Placement; Canonical, Target : Pdflib.Geometry.Point);
   --  Compute a fixed 512-pixel grid cell, intersected with the page.
   --  @param Item Page placement.
   --  @param Column Zero-based horizontal index.
   --  @param Row Zero-based vertical index.
   --  @return Empty for a cell outside the page.
   function Tile (Item : Placement; Column, Row : Natural) return Pdflib.Rendering.Pixel_Rectangle;
   --  Continuous layout in integer framebuffer pixels.
   type Page_Index is limited private;
   --  Empty the layout.
   --  @param Index Page index.
   procedure Reset (Index : in out Page_Index);
   --  Append a page after the preceding extent.
   --  @param Index Ordered page index.
   --  @param Item New placement.
   --  @param Gap Pixel separation before this page.
   --  @param Result Reject invalid extents or over 50,000 pages.
   procedure Append (Index : in out Page_Index; Item : Placement; Gap : Natural; Result : out Pdflib.Status);
   --  Total stacked height.
   --  @param Index Page index.
   --  @return Framebuffer pixels.
   function Height (Index : Page_Index) return Long_Long_Integer;
   --  Locate the first page ending below the scroll offset by binary search.
   --  @param Index Page index.
   --  @param Y Scroll offset.
   --  @return One-based page, zero after the end.
   function Locate (Index : Page_Index; Y : Long_Long_Integer) return Natural;
   --  Get a centered page origin with vertical scrolling applied.
   --  @param Index Page index.
   --  @param Page One-based index.
   --  @param Width Viewport width.
   --  @param Scroll Vertical scroll offset.
   --  @return Top left in framebuffer pixels.
   function Origin
     (Index : Page_Index; Page, Width : Positive; Scroll : Long_Long_Integer) return Pdflib.Geometry.Point;
   --  Where Factor sits along a zoom slider Span pixels long, on a logarithmic scale from the least zoom to the
   --  most, as Files' zoom slider has its zoom.
   --  @param Factor The zoom.
   --  @param Span The slider's track, in pixels.
   --  @return Pixels from the track's start, 0 .. Span.
   function Slider_Offset (Factor : Zoom; Span : Natural) return Natural;
   --  The zoom at Offset along a slider Span pixels long, to a whole percent; an offset off the track is its end.
   --  @param Offset Pixels from the track's start.
   --  @param Span The slider's track, in pixels.
   --  @return The zoom there.
   function Slider_Zoom (Offset : Integer; Span : Positive) return Zoom;
private
   type Extent is record
      Top, Past : Long_Long_Integer;
      Width : Natural;
   end record;
   package Extents is new Ada.Containers.Vectors (Positive, Extent);
   type Page_Index is limited record
      Rows : Extents.Vector;
   end record;
end Viewer_Layout;
