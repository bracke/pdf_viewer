--  Single owner of the empty reader frame and its presentation resources.
package Viewer_Window is
   --  Build the reader frame, optionally presenting until closed or five verified smoke frames.
   --  @param Title Window caption and toolbar text.
   --  @param Welcome Empty document message.
   --  @param Quit Keyboard hint.
   --  @param Headless Build a submission without GLFW.
   --  @param Smoke Check glyph ink, image updates and clipping on a live surface.
   --  @return True when the requested frame checks succeeded.
   function Show (Title, Welcome, Quit : String; Headless, Smoke : Boolean) return Boolean;

   --  The interface's face, found as Files finds its own: the host's preferred monospaced font, as guikit lays text
   --  out in fixed cells, else the bundled DejaVu Sans Mono.
   --  @return The font file's path.
   function Interface_Font return String;
end Viewer_Window;
