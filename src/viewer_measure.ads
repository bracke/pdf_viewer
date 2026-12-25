with Pdflib.Geometry;
with Pdflib.Text;
with Viewer_Layout;
--  Distances between two points on a page, and the quad that shows them.
package Viewer_Measure is
   --  Straight distance between two canonical points.
   --  @param From First point in canonical page space.
   --  @param To Second point in canonical page space.
   --  @return Distance in points, a seventy-second of an inch.
   function Distance (From, To : Pdflib.Geometry.Point) return Long_Float;
   --  Write a non-negative value with one decimal.
   --  @param Value Amount to show.
   --  @param Mark Decimal separator of the user's language.
   --  @return The rounded value, such as 12.5.
   function Decimal (Value : Long_Float; Mark : String) return String;
   --  A bar Half_Width framebuffer pixels either side of the line between
   --  two points, extended by as much at both ends. A single point gives a
   --  square around it.
   --  @param Mapping Page placement in the framebuffer.
   --  @param From First point in canonical page space.
   --  @param To Second point in canonical page space.
   --  @param Half_Width Half the bar's width in framebuffer pixels.
   --  @return Corners in canonical page space, in order around the bar.
   function Bar
     (Mapping : Viewer_Layout.Placement; From, To : Pdflib.Geometry.Point; Half_Width : Long_Float)
      return Pdflib.Text.Quad;
end Viewer_Measure;
