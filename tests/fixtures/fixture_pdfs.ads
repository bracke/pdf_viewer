with Pdflib;
--  Synthetic, single-page documents for the public API probes.
package Fixture_PDFs is
   --  Convert raw file contents without character transcoding.
   function Bytes (Data : String) return Pdflib.Byte_Array;

   --  A page with searchable text, an outline, a link and a widget without AP.
   function Basic return Pdflib.Byte_Array;

   --  Duplicate labels, nested destinations, actions and a protected field.
   function Navigation_Sample return Pdflib.Byte_Array;

   --  Invisible repeated characters exceeding the UI match window.
   function Repeated return Pdflib.Byte_Array;

   --  Repeated matches, accents, invisible and rotated text.
   function Text_Pages return Pdflib.Byte_Array;

   --  Invisible mapped text with a ligature, Hebrew and vertical CJK columns.
   function Scripts return Pdflib.Byte_Array;

   --  A red appearance with NoZoom and NoRotate on a rotated page.
   function Fixed return Pdflib.Byte_Array;

   --  A heading in 24 points over two paragraphs in 12: three lines, the second ending in a hyphen, then one more
   --  after a gap.
   function Layout return Pdflib.Byte_Array;

   --  Two pages. The first: a red heading in Helvetica-Bold, a line in Times-Italic, a table of three rows of two
   --  cells, a grey picture of 60 by 40 points and a line below it. The second: two columns of four lines each, on
   --  the same baselines.
   function Rich_Layout return Pdflib.Byte_Array;
   --  One page with four layers, each drawing a line of text: Alpha (on), Beta (off), Gamma (on and locked)
   --  and Delta (off), with Beta and Delta in one radio group.
   function Layered return Pdflib.Byte_Array;
   --  Four page rotations with a negative box origin, cropping and UserUnit.
   function Mixed return Pdflib.Byte_Array;

   --  Count blank pages of 200 by 160 points, for lists of thumbnails longer than a window.
   --  @param Count How many pages.
   --  @return The document.
   function Blank_Pages (Count : Positive) return Pdflib.Byte_Array;

   --  Wrap a grayscale scan with a fully opaque one-sample soft mask.
   function Masked (Data : String) return Pdflib.Byte_Array;

   --  Wrap a trusted compressed fixture at its native dimensions.
   function Scan (Data : String; JPX : Boolean) return Pdflib.Byte_Array;
end Fixture_PDFs;
