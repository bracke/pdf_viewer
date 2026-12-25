with Guikit.Draw;
--  A lens that shows the page under the pointer at twice its size, made
--  from the page images already in the frame.
package Viewer_Magnifier is
   --  Most page images the lens repeats in one frame.
   Most_Images : constant := 8;
   --  The square lens around a point, kept inside an area.
   --  @param X Pointer column in framebuffer pixels.
   --  @param Y Pointer row in framebuffer pixels.
   --  @param Size Side of the lens in framebuffer pixels.
   --  @param Area Visible document area.
   --  @return The lens, empty when the point is outside Area.
   function Lens (X, Y : Integer; Size : Positive; Area : Guikit.Draw.Image_Rectangle)
                  return Guikit.Draw.Image_Rectangle;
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
