with Ada.Containers.Vectors;
with Ada.Streams;
with Ada.Strings.Unbounded;
with Pdflib;
with Pdflib.Cancellation;
with Pdflib.Documents;
with Pdflib.Geometry;
with Pdflib.Media;

--  A document's embedded sound and video: listed, and made ready to play on
--  the user's request (Viewer_Media.Preparing). The bytes are decoded only by videolib and audiolib,
--  which execute nothing; data the document only names outside itself is
--  never fetched.
package Viewer_Media is

   subtype Bytes is Ada.Streams.Stream_Element_Array;

   --  One sound or video.
   --  @field Index Its position for Pdflib.Media.Read_Media.
   --  @field Kind Which annotation names it.
   --  @field Name Its name, safe UTF-8.
   --  @field Media_Type Its stated MIME type, safe UTF-8.
   --  @field Description The annotation's text, safe UTF-8.
   --  @field Location Where data that is not embedded would be, safe UTF-8.
   --  @field Page The page of the annotation.
   --  @field Placed Whether Rect holds the annotation's place.
   --  @field Rect The annotation's place in canonical page space.
   --  @field Embedded Whether its data is in the document, so it can be played.
   --  @field Format A Sound annotation's sample format.
   type Summary is record
      Index : Positive := 1;
      Kind : Pdflib.Media.Media_Kind := Pdflib.Media.Clip;
      Name, Media_Type, Description, Location : Ada.Strings.Unbounded.Unbounded_String;
      Page : Positive := 1;
      Placed : Boolean := False;
      Rect : Pdflib.Geometry.Rectangle;
      Embedded : Boolean := False;
      Format : Pdflib.Media.Sound_Format;
   end record;

   --  Media in listing order.
   package Lists is new Ada.Containers.Vectors (Positive, Summary);

   --  The most media shown for one document.
   Most_Media : constant := 256;

   --  The most bytes of embedded data, or of decoded sound, made ready for playing.
   Most_Bytes : constant := 256 * 1024 * 1024;

   --  List the document's sound and video.
   --  @param Doc An open document.
   --  @param Cancel Worker cancellation token.
   --  @param Value The summaries.
   --  @param Partial Listing failed or was capped.
   procedure Read
     (Doc : Pdflib.Documents.Document; Cancel : Pdflib.Cancellation.Token_Access; Value : out Lists.Vector;
      Partial : out Boolean);

   type Bytes_Access is access Bytes;

   --  Free owned bytes.
   --  @param Data The bytes; null afterwards.
   procedure Free (Data : in out Bytes_Access);

   --  Media made ready to play.
   --  @field Video The container's bytes when it has a video track videolib plays, else null.
   --  @field Wave The sound as a 16-bit PCM WAV file's bytes, else null.
   --  @field Rate The sound's frames per second.
   --  @field Channels The sound's channels.
   --  @field Title The name shown while it plays.
   type Prepared is record
      Video : Bytes_Access;
      Wave : Bytes_Access;
      Rate : Natural := 0;
      Channels : Natural := 0;
      Title : Ada.Strings.Unbounded.Unbounded_String;
   end record;

   --  Free what Prepare made.
   --  @param Item The media; empty afterwards.
   procedure Release (Item : in out Prepared);

   --  A Sound annotation's samples as 16-bit PCM: values of Format.Bits bits packed high bit
   --  first, interleaved, unsigned (Raw), two's complement (Signed), or 8-bit G.711 mu-law
   --  or A-law, scaled to 16 bits; a partial last frame is dropped.
   --  @param Format The sample format.
   --  @param Data The decoded stream.
   --  @return Little-endian 16-bit samples, interleaved.
   function Sound_Samples (Format : Pdflib.Media.Sound_Format; Data : Bytes) return Bytes;

   --  A WAV file holding 16-bit PCM samples.
   --  @param Samples Little-endian 16-bit samples, interleaved.
   --  @param Rate Frames per second.
   --  @param Channels Channels.
   --  @return The file's bytes.
   function Wave_File (Samples : Bytes; Rate, Channels : Positive) return Bytes;

private

   package Byte_Vectors is new Ada.Containers.Vectors (Positive, Ada.Streams.Stream_Element, Ada.Streams."=");

   --  A Sound annotation's samples, appended to Output as Sound_Samples describes.
   procedure Decode_Sound (Format : Pdflib.Media.Sound_Format; Data : Bytes; Output : in out Byte_Vectors.Vector);

   --  A WAV file of 16-bit samples, on the heap.
   function Wave_Of (Samples : Byte_Vectors.Vector; Rate, Channels : Positive) return Bytes_Access;

   --  Bytes on the heap.
   function To_Bytes (Data : Byte_Vectors.Vector) return Bytes_Access;

end Viewer_Media;
