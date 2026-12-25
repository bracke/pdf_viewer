with Ada.Strings.Unbounded;
with Guikit.Draw;
with Hostkit;
with Hostkit.Host;
with Imagelib;
--  Copy a part of the page as an image: the pixels already in the frame,
--  encoded as PNG and handed to the system clipboard on a task of its own.
package Viewer_Snapshots is
   --  Largest side of a copied region in framebuffer pixels.
   Most_Side : constant := 2_048;
   --  @enum Idle Nothing is being copied.
   --  @enum Busy A copy is under way.
   --  @enum Copied The last copy reached the clipboard.
   --  @enum Failed The last copy could not be made.
   --  @enum Unsupported This system has no way to take an image.
   type State is (Idle, Busy, Copied, Failed, Unsupported);
   --  The frame's images inside a region, drawn over white.
   --  @param Images Page images, highlights and other quads, in drawing order.
   --  @param Region Framebuffer rectangle, at most Most_Side on each side.
   --  @return The region as opaque RGBA.
   function Compose
     (Images : Guikit.Draw.Image_Quad_Vectors.Vector; Region : Guikit.Draw.Image_Rectangle) return Imagelib.Image
     with Pre => Region.Width in 1 .. Most_Side and then Region.Height in 1 .. Most_Side;
   --  The program that puts a PNG file on the clipboard.
   --  @param Host The system.
   --  @param Wayland A Wayland session.
   --  @param X11 An X11 session.
   --  @param Path The PNG file.
   --  @param Program Program to run.
   --  @param Arguments Its arguments.
   --  @param From_Input The program reads the file on standard input.
   --  @return False when the system has none.
   function Command
     (Host : Hostkit.Host.Kind; Wayland, X11 : Boolean; Path : String;
      Program : out Ada.Strings.Unbounded.Unbounded_String; Arguments : out Hostkit.String_Vectors.Vector;
      From_Input : out Boolean) return Boolean;
   --  Start copying an image; ignored while a copy is under way.
   --  @param Picture The image.
   --  @param Deliver Hand it to the clipboard; False only encodes it.
   procedure Start (Picture : Imagelib.Image; Deliver : Boolean);
   --  Where the last copy stands; Copied, Failed and Unsupported are
   --  reported once and then read as Idle.
   --  @return The state.
   function Poll return State;
end Viewer_Snapshots;
