with Ada.Containers.Indefinite_Hashed_Maps;
with Ada.Strings.Hash;
with Ada.Strings.Unbounded;
with Hostkit.Resources;
with Viewer_Files;

package body Viewer_Icons is

   use Guikit.Draw;

   package Icon_Maps is new Ada.Containers.Indefinite_Hashed_Maps
     (Key_Type => String, Element_Type => Icon_Asset, Hash => Ada.Strings.Hash, Equivalent_Keys => "=");

   Known : Icon_Maps.Map;

   --  An icon file is a few kilobytes; anything larger is not one.
   Largest_File : constant := 65_536;

   function Read (Name : String) return Icon_Asset is
      Path : constant String := Hostkit.Resources.Beside_Executable ("share/toolbar/" & Name & ".icon");
   begin
      if Path = "" then
         return (others => <>);
      end if;
      return Parse_Icon_Asset (Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Path, Largest_File)));
   exception
      --  AQ: audited exception boundary. A missing or unreadable icon draws nothing, as a malformed one does.
      when Viewer_Files.File_Error =>
         return (others => <>);
   end Read;

   function Shape (Name : String) return Icon_Asset is
      Position : constant Icon_Maps.Cursor := Known.Find (Name);
   begin
      if Icon_Maps.Has_Element (Position) then
         return Icon_Maps.Element (Position);
      end if;
      Known.Insert (Name, Read (Name));
      return Known.Element (Name);
   end Shape;

   procedure Draw
     (Into : in out Triangle_Command_Vectors.Vector; Icon : Icon_Asset; X, Y, Size : Natural; Color : Render_Color)
   is
   begin
      Draw (Into, Icon, X, Y, Size, Role_Colors'(others => Color));
   end Draw;

   procedure Draw
     (Into : in out Triangle_Command_Vectors.Vector; Icon : Icon_Asset; X, Y, Size : Natural; Colors : Role_Colors)
   is
      --  A grid coordinate on the frame, at sub-pixel precision, so small icons keep their proportions.
      function PX (G : Natural) return Float is (Float (X) + Float (Size) * Float (G) / Float (Icon.Grid));
      function PY (G : Natural) return Float is (Float (Y) + Float (Size) * Float (G) / Float (Icon.Grid));
   begin
      if not Icon.Valid or else Size = 0 then
         return;
      end if;
      for R of Icon.Rectangles loop
         declare
            X1 : constant Float := PX (R.Grid_X);
            Y1 : constant Float := PY (R.Grid_Y);
            X2 : constant Float := PX (R.Grid_X + R.Grid_W);
            Y2 : constant Float := PY (R.Grid_Y + R.Grid_H);
         begin
            Into.Append (Triangle_Command'(X1, Y1, X2, Y1, X2, Y2, Colors (R.Role)));
            Into.Append (Triangle_Command'(X1, Y1, X2, Y2, X1, Y2, Colors (R.Role)));
         end;
      end loop;
      for T of Icon.Triangles loop
         Into.Append (Triangle_Command'(PX (T.X1), PY (T.Y1), PX (T.X2), PY (T.Y2), PX (T.X3), PY (T.Y3),
                                        Colors (T.Role)));
      end loop;
   end Draw;

end Viewer_Icons;
