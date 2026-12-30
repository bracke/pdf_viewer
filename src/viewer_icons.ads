with Guikit.Draw;

--  The toolbar's icons: shapes on a square grid, read from share/toolbar beside the program, in the format
--  Guikit.Draw.Parse_Icon_Asset reads. Used by the window's drawing only, so from one task.
package Viewer_Icons is

   --  The icon Name, read and parsed the first time it is asked for.
   --
   --  @param Name The icon's file name without ".icon", such as "back".
   --  @return The icon; Valid is False when its file is missing or malformed.
   function Shape (Name : String) return Guikit.Draw.Icon_Asset;

   --  Append an icon's shapes, fitted to a square, as triangles in one colour.
   --
   --  @param Into The triangles of the frame.
   --  @param Icon The icon; an invalid one adds nothing.
   --  @param X The square's left edge in pixels.
   --  @param Y The square's top edge in pixels.
   --  @param Size The square's side in pixels.
   --  @param Color The icon's colour.
   procedure Draw
     (Into : in out Guikit.Draw.Triangle_Command_Vectors.Vector; Icon : Guikit.Draw.Icon_Asset; X, Y, Size : Natural;
      Color : Guikit.Draw.Render_Color);

   --  The icons drawn over the frame, such as the file chooser's, come from guikit's icon atlas: Files' file icons and
   --  toolbar glyphs, which every program that lists files draws. Their names, as an icon command's Icon_Id.
   Folder_Icon : constant String := "folder";
   Pdf_Icon : constant String := "pdf";
   Back_Icon : constant String := "toolbar-back";
   Forward_Icon : constant String := "toolbar-forward";
   Parent_Icon : constant String := "toolbar-parent";
   --  The theme name an icon command passes for the high-contrast set, which outlines a file icon.
   High_Contrast_Theme : constant String := "high-contrast";

end Viewer_Icons;
