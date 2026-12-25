with Ada.Numerics.Long_Elementary_Functions;
with Ada.Strings.Fixed;
package body Viewer_Measure is
   use Pdflib.Geometry;
   package Math renames Ada.Numerics.Long_Elementary_Functions;

   function Distance (From, To : Point) return Long_Float is
     (Math.Sqrt ((To.X - From.X) ** 2 + (To.Y - From.Y) ** 2));

   function Decimal (Value : Long_Float; Mark : String) return String is
      Tenths : constant Long_Long_Integer :=
        Long_Long_Integer (Long_Float'Min (1.0E15, Long_Float'Max (0.0, Value)) * 10.0);
      function Image (N : Long_Long_Integer) return String is
        (Ada.Strings.Fixed.Trim (N'Image, Ada.Strings.Left));
   begin
      return Image (Tenths / 10) & Mark & Image (Tenths mod 10);
   end Decimal;

   function Bar
     (Mapping : Viewer_Layout.Placement; From, To : Point; Half_Width : Long_Float)
      return Pdflib.Text.Quad
   is
      A : constant Point := Viewer_Layout.Forward (Mapping, From);
      B : constant Point := Viewer_Layout.Forward (Mapping, To);
      Length : constant Long_Float := Math.Sqrt ((B.X - A.X) ** 2 + (B.Y - A.Y) ** 2);
      DX : constant Long_Float := (if Length < 1.0 then Half_Width else (B.X - A.X) / Length * Half_Width);
      DY : constant Long_Float := (if Length < 1.0 then 0.0 else (B.Y - A.Y) / Length * Half_Width);
      function Back (X, Y : Long_Float) return Point is (Viewer_Layout.Inverse (Mapping, (X, Y)));
   begin
      return [Back (A.X - DX - DY, A.Y - DY + DX), Back (B.X + DX - DY, B.Y + DY + DX),
              Back (B.X + DX + DY, B.Y + DY - DX), Back (A.X - DX + DY, A.Y - DY - DX)];
   end Bar;
end Viewer_Measure;
