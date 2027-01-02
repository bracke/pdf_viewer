with Ada.Strings.Unbounded;
with Pdflib.Geometry;
with Viewer_State;
--  Signature pictures made in the viewer, as SVG: a name typed in a flowing italic, or strokes drawn with the pen.
package Viewer_Signature_Art is
   --  The longest typed signature, in characters.
   Longest_Name : constant := 64;
   --  The most points a drawn signature keeps.
   Most_Points : constant := 20_000;
   --  A drawn signature.
   --  @field SVG The SVG document; empty when there was nothing to draw.
   --  @field Box Where the strokes lie on their page, in canonical page space, widened by half a line.
   type Drawing is record
      SVG : Ada.Strings.Unbounded.Unbounded_String;
      Box : Pdflib.Geometry.Rectangle := ((0.0, 0.0), (0.0, 0.0));
   end record;
   --  Name set in a flowing italic, dark blue on a transparent ground.
   --  @param Name The signer's name, UTF-8.
   --  @return The SVG document, or empty when Name is empty, longer than Longest_Name characters, not UTF-8 or
   --  holds a control character.
   function Typed (Name : String) return String;
   --  The strokes of Inks, ink marks of one page, in their colours and widths, on a transparent ground the size
   --  of their box, drawn four times finer than a point.
   --  @param Inks The marks.
   --  @return The drawing; its SVG is empty when Inks has no points or more than Most_Points.
   function Drawn (Inks : Viewer_State.Marks.Vector) return Drawing;
end Viewer_Signature_Art;
