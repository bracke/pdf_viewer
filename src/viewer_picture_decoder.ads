with Guikit.Shared_Bytes;
--  A picture decoded on a task of its own, so the page can show it before it is written into a copy: the
--  picture a copy is about to place (Viewer_Picture_Preview) and the signature picture (Viewer_Signature_Picture)
--  each have an instance.
generic
package Viewer_Picture_Decoder is
   --  Longest side of the decoded preview in pixels; the copy itself uses the picture at its full size.
   Most_Side : constant := 1_024;
   --  @enum Idle No preview is wanted or under way.
   --  @enum Busy The picture is being read and decoded.
   --  @enum Ready The decoded picture can be taken.
   --  @enum Failed The file could not be read or is not a picture Imagelib decodes.
   type State is (Idle, Busy, Ready, Failed);
   --  An opacity in percent, as the picture's fading is chosen.
   subtype Percent is Natural range 0 .. 100;
   --  Start reading and decoding the picture at Path; ignored while another is under way.
   --  @param Path The picture file.
   --  @param Started Whether the decode began.
   procedure Start (Path : String; Started : out Boolean);
   --  Where the preview stands; Ready and Failed stay until Forget.
   --  @return The state.
   function Poll return State;
   --  The decoded picture as straight RGBA rows from the top, Width by Height; empty unless Ready. Below full
   --  opacity its alpha is scaled, as the copy will fade it; the faded copy is kept while the opacity stays.
   --  @param Pixels Its bytes.
   --  @param Width Its width in pixels.
   --  @param Height Its height in pixels.
   --  @param Opacity How opaque it is shown, in percent.
   procedure Take (Pixels : out Guikit.Shared_Bytes.Bytes; Width, Height : out Natural; Opacity : Percent := 100);
   --  Drop the picture, once the copy is written or the dialog is left; a decode under way is dropped when it ends.
   procedure Forget;
end Viewer_Picture_Decoder;
