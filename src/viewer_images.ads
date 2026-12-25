with Guikit.Draw;
with Guikit.Shared_Bytes;
with Pdflib.Rendering;
with Viewer_Sessions;

--  Frame-thread image cache. Entries own immutable RGBA8 bytes.
package Viewer_Images is
   --  Up to 40 one-mebibyte textures: a full view and a sharp magnifier lens. Submissions hold their own references.
   type Cache is limited private;
   --  Install pixels from a current tile completion.
   --  @param Store Frame cache.
   --  @param Version Accepted result generation.
   --  @param Request Render settings.
   --  @param Surface Opaque white-backed PDF tile.
   --  @param Outcome Rendering status including incomplete appearances.
   --  @param Result Conversion or admission status.
   --  @param Dark Store the pixels with their lightness inverted (Darken).
   procedure Put
     (Store : in out Cache; Version : Viewer_Sessions.Stamp; Request : Viewer_Sessions.Tile_Request;
      Surface : Pdflib.Rendering.Surface; Outcome : Pdflib.Status; Result : out Pdflib.Status;
      Dark : Boolean := False);
   --  Invert the lightness of opaque RGBA pixels while keeping their hue, for
   --  reading at night. White paper becomes black and pure colours stay. Each
   --  channel moves by 255 minus the pixel's largest and smallest channel, so
   --  the result stays in range and applying it twice restores the pixel.
   --  @param Pixels RGBA bytes, four per pixel; alpha is left unchanged.
   procedure Darken (Pixels : in out Pdflib.Byte_Array);
   --  Emit an exact tile above the page background, clipped to the viewport.
   --  @param Store Frame cache.
   --  @param Version Current session generation.
   --  @param Request Required page grid cell.
   --  @param X Left edge of the tile in framebuffer pixels.
   --  @param Y Top edge of the tile in framebuffer pixels.
   --  @param Clip Visible viewport.
   --  @param Commands Destination for a shared quad on a hit.
   --  @param Result Render outcome or Invalid_State on a cache miss.
   procedure Emit
     (Store : in out Cache; Version : Viewer_Sessions.Stamp; Request : Viewer_Sessions.Tile_Request;
      X, Y : Integer; Clip : Guikit.Draw.Image_Rectangle; Commands : in out Guikit.Draw.Image_Quad_Vectors.Vector;
      Result : out Pdflib.Status);
   --  Release a retired document's image references.
   --  @param Store Frame cache.
   --  @param Id Retired session.
   procedure Retire (Store : in out Cache; Id : Viewer_Sessions.Session_Id);
private
   type Slot is record
      Age : Viewer_Sessions.Generation := 0;
      Version : Viewer_Sessions.Stamp;
      Request : Viewer_Sessions.Tile_Request;
      Width, Height : Positive := 1;
      Data : Guikit.Shared_Bytes.Bytes;
      Outcome : Pdflib.Status := Pdflib.Invalid_State;
   end record;
   type Slots is array (1 .. 40) of Slot;
   type Cache is limited record
      Values : Slots;
      Clock : Viewer_Sessions.Generation := 0;
   end record;
end Viewer_Images;
