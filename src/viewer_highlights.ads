with Guikit.Draw;
with Viewer_Layout;
with Viewer_Text;
--  Rasterize oriented selection quads separately from cached page pixels.
package Viewer_Highlights is
   --  Palette slots stored with local annotations.
   subtype Ink is Natural range 0 .. 3;
   --  One color for each quad in the overlay.
   type Colors is array (Positive range <>) of Ink;
   --  Append transparent highlight tiles clipped to the page viewport.
   --  @param Boxes Canonical clusters in page order.
   --  @param Page Physical page.
   --  @param Mapping Framebuffer transform.
   --  @param Clip Visible document area.
   --  @param Images Page images followed by highlights.
   --  @param Tints Per-quad palette slots. An empty array draws the temporary selection.
   --  @param Budget Remaining frame tile allowance.
   --  @param Limited_Output Set when the frame budget is exhausted.
   procedure Draw
     (Boxes : Viewer_Text.Regions.Vector; Page : Positive; Mapping : Viewer_Layout.Placement;
      Clip : Guikit.Draw.Image_Rectangle; Images : in out Guikit.Draw.Image_Quad_Vectors.Vector;
      Limited_Output : out Boolean; Budget : Natural := 20; Tints : Colors := [])
     with Pre => Tints'Length = 0 or else Tints'Length = Boxes.Last_Index;
end Viewer_Highlights;
