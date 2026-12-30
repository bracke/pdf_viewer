with Ada.Containers.Indefinite_Vectors;
with Pdflib.Page_Copies;

--  Stamp text in any script: text Helvetica cannot draw is shaped and put in the order it is shown, as Guikit lays
--  out the interface's text, and drawn in a TrueType font pdflib embeds (pdflib D64).
package Viewer_Stamp_Text is

   --  Whether Helvetica draws Text as it is: printable Latin-1 only.
   --  @param Text The stamp's text.
   --  @return True when no character is outside U+0020 .. U+007E and U+00A0 .. U+00FF.
   function Is_Latin (Text : Wide_Wide_String) return Boolean;

   --  TrueType font files, in the order they are tried.
   package Font_Lists is new Ada.Containers.Indefinite_Vectors (Positive, String);

   --  The fonts a stamp may be drawn in: Bundled, then fonts the system usually has that cover Arabic, Urdu,
   --  Hebrew and Greek.
   --  @param Bundled The font shipped with the viewer.
   --  @return The candidates, Bundled first.
   function Stamp_Fonts (Bundled : String) return Font_Lists.Vector;

   --  Stamp ready to write: when any stamp's text is not Latin, the first of Fonts that has a glyph for every
   --  character the stamps need (the digits too) is named as the stamping's font, or the first of Fonts when
   --  none has, and every stamp's text is shaped (Arabic letters in their joined forms), mirrored and put in
   --  display order, {page}, {pages} and {bates} kept as they are. Latin text alone is left for Helvetica.
   --  @param Stamp The stamps as asked for.
   --  @param Fonts TrueType font files; none to leave Stamp as it is.
   --  @return The stamping to write.
   function Prepared (Stamp : Pdflib.Page_Copies.Stamping; Fonts : Font_Lists.Vector)
     return Pdflib.Page_Copies.Stamping;

   --  One line of text in display order, as Prepared lays it out.
   --  @param Text Text in reading order.
   --  @param Has_Glyph Whether the font draws a code point; null for any.
   --  @return The code points left to right as shown.
   function Display_Order
     (Text : Wide_Wide_String; Has_Glyph : access function (Codepoint : Natural) return Boolean := null)
      return Wide_Wide_String;

end Viewer_Stamp_Text;
