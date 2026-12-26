with Ada.Strings.Unbounded;
with Pdflib.Geometry;
with Viewer_Highlights;
with Viewer_Layout;
with Viewer_State;
with Viewer_Text;
with Ada.Containers.Indefinite_Vectors;
--  Ink, rectangles, ellipses, text boxes, lines and arrows drawn with the
--  pointer, moved and resized afterwards, and the bars that show them over the page.
package Viewer_Drawings is
   --  Where a drawing is held while it is adjusted.
   --  @enum None Not on the drawing.
   --  @enum Inside On the drawing or within reach of it: dragging moves it.
   --  @enum Lower_Left The lower left corner of its extent: dragging resizes it from the opposite corner.
   --  @enum Lower_Right The lower right corner.
   --  @enum Upper_Right The upper right corner.
   --  @enum Upper_Left The upper left corner.
   --  @enum Left_Side The left side of its extent: dragging resizes it across, from the right side.
   --  @enum Bottom_Side The bottom side: dragging resizes it up and down, from the top side.
   --  @enum Right_Side The right side.
   --  @enum Top_Side The top side.
   type Grip is (None, Inside, Lower_Left, Lower_Right, Upper_Right, Upper_Left, Left_Side, Bottom_Side,
                 Right_Side, Top_Side);
   --  The corners that resize, in the order of Grip.
   subtype Corner is Grip range Lower_Left .. Upper_Left;
   --  The drawing tool and the stroke or shape being drawn.
   --  @field Active A drawing tool is chosen.
   --  @field Tool The kind of drawing it makes.
   --  @field Points The stroke so far, or a shape's two corners, in canonical page space.
   --  @field Page The page drawn on while the button is held; zero when it is up.
   --  @field Boxing The note dialog is open for a new text box with these Points.
   --  @field Color The palette slot of new drawings.
   --  @field Width The line width of new drawings, in points.
   --  @field Mapping The placement of Page when the button went down.
   --  @field Box_Page The page of the text box the note dialog is open for.
   --  @field Adjusting The adjusting tool is chosen instead of a drawing tool.
   --  @field Chosen The mark being adjusted, or zero.
   --  @field Held Where it is held while the button is down.
   --  @field From Where the button went down, in canonical page space.
   --  @field Moved The mark as the drag has moved or resized it so far.
   --  @field Existing The details row of the document's own annotation being adjusted, or 0.
   --  @field Stamp_Text The text the next stamp proposes: the last one's; empty for the default.
   type Draft is record
      Active : Boolean := False;
      Tool : Viewer_State.Drawing_Kind := Viewer_State.Ink;
      Points : Viewer_State.Point_Lists.Vector;
      Page : Natural := 0;
      Boxing : Boolean := False;
      Color : Viewer_Highlights.Ink := 4;
      Width : Natural range 1 .. 12 := 2;
      Mapping : Viewer_Layout.Placement;
      Box_Page : Positive := 1;
      Adjusting : Boolean := False;
      Chosen : Natural := 0;
      Held : Grip := None;
      From : Pdflib.Geometry.Point := (0.0, 0.0);
      Moved : Viewer_State.Mark;
      Existing : Natural := 0;
      Stamp_Text : Ada.Strings.Unbounded.Unbounded_String;
   end record;
   --  Whether a polygon tool click at a point closes the polygon being drawn: it has three corners or more and
   --  the point is within Reach of the first.
   --  @param Item The draft.
   --  @param Page The page under the pointer.
   --  @param At_Point The pointer in canonical page space.
   --  @param Reach How near the first corner closes, in canonical units.
   --  @return Whether the click closes it.
   function Closes (Item : Draft; Page : Positive; At_Point : Pdflib.Geometry.Point; Reach : Long_Float)
     return Boolean;
   --  End the polygon being drawn.
   --  @param Item The draft; no polygon is drawn afterwards.
   --  @param Result The polygon, when Ready.
   --  @param Ready Whether it has three corners or more.
   procedure Close_Polygon (Item : in out Draft; Result : out Viewer_State.Mark; Ready : out Boolean);
   --  The bounds of a drawing's points, in canonical page space.
   --  @param Item A drawing with at least one point.
   --  @return The smallest rectangle around its points.
   function Extent (Item : Viewer_State.Mark) return Pdflib.Geometry.Rectangle
     with Pre => not Item.Strokes.Is_Empty and then not Item.Strokes (1).Is_Empty;
   --  The sides that resize one way.
   subtype Side is Grip range Left_Side .. Top_Side;
   --  Where a point holds a drawing: a corner within Reach, else a side within Reach, else inside its extent
   --  widened by Reach.
   --  @param Item A drawing.
   --  @param At_Point A point in canonical page space.
   --  @param Reach How far from the drawing still holds it, in canonical units.
   --  @return The grip, or None.
   function Grip_At (Item : Viewer_State.Mark; At_Point : Pdflib.Geometry.Point; Reach : Long_Float) return Grip;
   --  The topmost drawing on Page that a point holds.
   --  @param Marks A document's marks.
   --  @param Page The page.
   --  @param At_Point A point in canonical page space.
   --  @param Reach How far from a drawing still holds it, in canonical units.
   --  @return Its index, or zero.
   function Drawing_At
     (Marks : Viewer_State.Marks.Vector; Page : Positive; At_Point : Pdflib.Geometry.Point; Reach : Long_Float)
      return Natural;
   --  A drawing moved by To - From when held Inside, or resized so the held corner follows the pointer and the
   --  opposite corner stays. Each way stays at least a point across unless the drawing was flat that way.
   --  @param Item A drawing.
   --  @param Held Where it is held.
   --  @param From Where the drag started, in canonical page space.
   --  @param To Where the pointer is now.
   --  @return The moved or resized drawing.
   function Adjusted
     (Item : Viewer_State.Mark; Held : Grip; From, To : Pdflib.Geometry.Point) return Viewer_State.Mark
     with Pre => not Item.Strokes.Is_Empty and then not Item.Strokes (1).Is_Empty;
   --  Lines of text.
   package Line_Lists is new Ada.Containers.Indefinite_Vectors (Positive, String);
   --  Break UTF-8 text into lines of at most Columns characters, at spaces where one is near enough and at
   --  line ends; a longer word is cut.
   --  @param Value The text.
   --  @param Columns The most characters in a line.
   --  @return The lines.
   function Wrap (Value : String; Columns : Positive) return Line_Lists.Vector;
   --  The highlighter pen's width in points, whatever the pen's.
   Highlighter_Width : constant := 12;
   --  The width a draft is drawn at: the pen's, or the highlighter's.
   --  @param Item The draft.
   --  @return Its line width in points.
   function Line_Width (Item : Draft) return Positive is
     (if Item.Tool in Viewer_State.Highlighter then Highlighter_Width else Item.Width);
   --  The next pen width: 1, 2, 4 and 8 points in turn.
   --  @param Width A line width.
   --  @return The width after it.
   function Next_Width (Width : Positive) return Positive is (if Width >= 8 then 1 else 2 * Width);
   --  Start a stroke, or a shape's first corner. With the polygon tool a press on the page of the polygon being
   --  drawn adds a corner instead.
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
   --  Points along the curve that annotated copies draw for an ink stroke: from its first point to the
   --  midpoint after it, through each midpoint pulled toward the point between, to its last point.
   --  @param Stroke The stroke's points.
   --  @return The curve's points, four for each point between the first and the last.
   function Smoothed (Stroke : Viewer_State.Point_Lists.Vector) return Viewer_State.Point_Lists.Vector;

   procedure Outline
     (Kind : Viewer_State.Drawing_Kind; Strokes : Viewer_State.Stroke_Lists.Vector; Page : Positive;
      Mapping : Viewer_Layout.Placement; Half_Width : Long_Float; Boxes : in out Viewer_Text.Regions.Vector;
      Room : Natural; Width : Long_Float := 2.0);
end Viewer_Drawings;
