with Guikit.Draw;
--  A lens that shows the page under the pointer at twice its size. It
--  starts from the page images already in the frame, stretched, and is
--  covered by tiles rendered at twice the zoom, or past the zoom's limit twice
--  the pixel density, as they arrive.
package Viewer_Magnifier is
   --  Most page images the lens repeats in one frame.
   Most_Images : constant := 8;
   --  The square lens around a point, kept inside an area.
   --  @param X Pointer column in framebuffer pixels.
   --  @param Y Pointer row in framebuffer pixels.
   --  @param Size Side of the lens in framebuffer pixels.
   --  @param Area Visible document area.
   --  @return The lens, empty when the point is outside Area.
   --  The zoom and pixel density of tiles with twice the pixels of the page shown: twice the zoom, or past
   --  Zoom_Limit twice the density, which renders the same pixels.
   --  @param Factor The page's zoom.
   --  @param Scale The display's pixel density.
   --  @param Zoom_Limit The highest zoom.
   --  @param Density_Limit The highest density.
   --  @param Zoom The tiles' zoom.
   --  @param Density The tiles' density.
   --  @param Possible Whether neither limit is passed.
   procedure Doubled (Factor, Scale, Zoom_Limit, Density_Limit : Long_Float; Zoom, Density : out Long_Float;
                      Possible : out Boolean);
   function Lens (X, Y : Integer; Size : Positive; Area : Guikit.Draw.Image_Rectangle)
                  return Guikit.Draw.Image_Rectangle;
   --  The tiles of a page rendered at twice its zoom that a lens shows.
   --  @field Found Whether the lens shows any of the page.
   --  @field First_Column First tile column.
   --  @field Last_Column Last tile column.
   --  @field First_Row First tile row.
   --  @field Last_Row Last tile row.
   --  @field Origin_X Left edge of the doubled page in framebuffer pixels.
   --  @field Origin_Y Top edge of the doubled page in framebuffer pixels.
   type Cell_Range is record
      Found : Boolean := False;
      First_Column, Last_Column, First_Row, Last_Row : Natural := 0;
      Origin_X, Origin_Y : Integer := 0;
   end record;
   --  Which tiles of a doubled page fall in a lens, the page being doubled about the pointer.
   --  @param Inner The lens, from Lens.
   --  @param X Pointer column in framebuffer pixels.
   --  @param Y Pointer row in framebuffer pixels.
   --  @param Page The page at its shown size, in framebuffer pixels.
   --  @param Edge Side of a tile in pixels.
   --  @return The tile range and the doubled page's origin.
   function Cells (Inner : Guikit.Draw.Image_Rectangle; X, Y : Integer; Page : Guikit.Draw.Image_Rectangle;
                   Edge : Positive) return Cell_Range;
   --  Append a framed lens: the page images under the point, doubled about
   --  it and clipped to the lens. Images appended before First are not read.
   --  @param Images Frame images; the lens goes at the end.
   --  @param First First page image to repeat.
   --  @param X Pointer column in framebuffer pixels.
   --  @param Y Pointer row in framebuffer pixels.
   --  @param Size Side of the lens in framebuffer pixels.
   --  @param Area Visible document area.
   --  @param Border Width of the lens frame in framebuffer pixels.
   procedure Draw
     (Images : in out Guikit.Draw.Image_Quad_Vectors.Vector; First : Positive; X, Y : Integer; Size : Positive;
      Area : Guikit.Draw.Image_Rectangle; Border : Natural);
end Viewer_Magnifier;
