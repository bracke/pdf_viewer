with Imagelib;

--  Page pictures in the image file formats the exports write: PNG, JPEG or TIFF, chosen by the file's ending.
package Viewer_Image_Files is

   --  An image file format.
   --  @enum PNG Lossless, through Imagelib.
   --  @enum JPEG Photographic, through Jpeglib at quality 90.
   --  @enum TIFF Lossless RGB, Deflate compressed, with the resolution recorded.
   type Image_Format is (PNG, JPEG, TIFF);

   --  The resolutions an export may be asked for, in dots per inch.
   subtype Resolution is Positive range 36 .. 1200;

   --  Whether a path ends in an ending an image export writes: .png, .jpg, .jpeg, .tif or .tiff, in any case.
   --  @param Path The path.
   --  @return True for one of them.
   function Is_Image_Path (Path : String) return Boolean;

   --  The ending of a path after its last full stop, as written.
   --  @param Path The path.
   --  @return The ending without the full stop, or "" when there is none.
   function Ending (Path : String) return String;

   --  The format a path's ending names.
   --  @param Path A path for which Is_Image_Path holds.
   --  @return Its format.
   function Format_Of (Path : String) return Image_Format
   with Pre => Is_Image_Path (Path);

   --  A picture encoded in a format.
   --  @param Picture The pixels, RGBA, alpha ignored.
   --  @param Format The format.
   --  @param DPI The resolution the picture was rendered at, recorded where the format has room.
   --  @param Ok False when the picture cannot be encoded.
   --  @return The file's bytes; empty when Ok is False.
   function Encoded
     (Picture : Imagelib.Image; Format : Image_Format; DPI : Resolution; Ok : out Boolean) return Imagelib.Byte_Array;

end Viewer_Image_Files;
