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

   --  The colour each of an icon's roles is drawn in, as Files colours its file icons.
   type Role_Colors is array (Guikit.Draw.Icon_Asset_Color_Role) of Guikit.Draw.Render_Color;

   --  Append an icon's shapes, fitted to a square, as triangles in their roles' colours.
   --
   --  @param Into The triangles of the frame.
   --  @param Icon The icon; an invalid one adds nothing.
   --  @param X The square's left edge in pixels.
   --  @param Y The square's top edge in pixels.
   --  @param Size The square's side in pixels.
   --  @param Colors The colour of each role.
   procedure Draw
     (Into : in out Guikit.Draw.Triangle_Command_Vectors.Vector; Icon : Guikit.Draw.Icon_Asset; X, Y, Size : Natural;
      Colors : Role_Colors);

end Viewer_Icons;
