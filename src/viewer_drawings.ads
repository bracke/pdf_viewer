with Pdflib.Geometry;
with Viewer_Highlights;
with Viewer_Layout;
with Viewer_State;
with Viewer_Text;
--  Ink, rectangles, ellipses and text boxes drawn with the pointer, and the
--  bars that show them over the page.
package Viewer_Drawings is
   --  The drawing tool and the stroke or shape being drawn.
   --  @field Active A drawing tool is chosen.
   --  @field Tool The kind of drawing it makes.
   --  @field Points The stroke so far, or a shape's two corners, in canonical page space.
   --  @field Page The page drawn on while the button is held; zero when it is up.
   --  @field Boxing The note dialog is open for a new text box with these Points.
   --  @field Color The palette slot of new drawings.
   --  @field Width The line width of new drawings, in points.
   type Draft is record
      Active : Boolean := False;
      Tool : Viewer_State.Drawing_Kind := Viewer_State.Ink;
      Points : Viewer_State.Point_Lists.Vector;
      Page : Natural := 0;
      Boxing : Boolean := False;
      Color : Viewer_Highlights.Ink := 4;
      Width : Natural range 1 .. 12 := 2;
   end record;
   --  The next pen width: 1, 2, 4 and 8 points in turn.
   --  @param Width A line width.
   --  @return The width after it.
   function Next_Width (Width : Positive) return Positive is (if Width >= 8 then 1 else 2 * Width);
   --  Start a stroke, or a shape's first corner.
   --  @param Item The draft.
   --  @param Page The page under the pointer.
   --  @param At_Point The pointer in canonical page space.
   procedure Press (Item : in out Draft; Page : Positive; At_Point : Pdflib.Geometry.Point);
   --  Extend the stroke, or move the shape's second corner. Ink keeps points
   --  at least Spacing apart and at most Viewer_State.Most_Points of them.
   --  @param Item The draft.
   --  @param At_Point The pointer in canonical page space.
   --  @param Spacing Least distance between kept ink points, in canonical units.
   procedure Drag (Item : in out Draft; At_Point : Pdflib.Geometry.Point; Spacing : Long_Float := 1.0);
   --  End the stroke or shape.
   --  @param Item The draft; its Page becomes zero.
   --  @param At_Point The pointer in canonical page space.
   --  @param Result A mark of the tool's kind on the draft's page when the drawing is big enough.
   --  @param Ready Whether Result is a drawing: two ink points, line ends a point apart, or corners a point
   --  apart both ways.
   procedure Release
     (Item : in out Draft; At_Point : Pdflib.Geometry.Point; Result : out Viewer_State.Mark; Ready : out Boolean);
   --  Append bars Half_Width framebuffer pixels wide along a drawing's lines.
   --  @param Kind A drawing kind.
   --  @param Strokes Its strokes.
   --  @param Page Its page.
   --  @param Mapping The page's placement in the framebuffer.
   --  @param Half_Width Half a bar's width in framebuffer pixels.
   --  @param Boxes Receives the bars.
   --  @param Room The most bars to append.
   --  @param Width The drawing's line width in points, which sizes an arrowhead as pdflib draws it.
   procedure Outline
     (Kind : Viewer_State.Drawing_Kind; Strokes : Viewer_State.Stroke_Lists.Vector; Page : Positive;
      Mapping : Viewer_Layout.Placement; Half_Width : Long_Float; Boxes : in out Viewer_Text.Regions.Vector;
      Room : Natural; Width : Long_Float := 2.0);
end Viewer_Drawings;
