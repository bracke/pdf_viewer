with Ada.Numerics.Long_Elementary_Functions;
package body Viewer_Layout is
   use Pdflib;
   use Geometry;
   procedure Place
     (Page : Pdflib.Pages.Page_Descriptor; Factor : Zoom; Scale : Density; Turn : Rotation;
      Item : out Placement; Result : out Pdflib.Status)
   is
      DPI : constant Long_Float := 96.0 * Factor * Scale;
      W, H : Natural;
      Valid : Boolean;
      M : Matrix;
   begin
      Item := (others => <>);
      Pages.Pixel_Size (Page, DPI, W, H, Result);
      if Result /= Success then
         return;
      elsif W = 0 or else H = 0 then
         Result := Invalid_Argument;
         return;
      end if;
      declare
         X : constant Long_Float := Page.Width * (DPI / 72.0);
         Y : constant Long_Float := Page.Height * (DPI / 72.0);
      begin
         case Turn is
            when 0 => M := Identity;
            when 90 => M := (0.0, 1.0, -1.0, 0.0, Y, 0.0);
            when 180 => M := (-1.0, 0.0, 0.0, -1.0, X, Y);
            when 270 => M := (0.0, -1.0, 1.0, 0.0, 0.0, X);
         end case;
      end;
      Item.Device := Multiply (Pages.Device_Transform (Page, DPI), M);
      Invert (Item.Device, Item.Back, Valid);
      if not Valid then
         Result := Resource_Limit_Exceeded;
         return;
      end if;
      Item.Width := (if Turn in 0 | 180 then W else H);
      Item.Height := (if Turn in 0 | 180 then H else W);
      Item.Turn := Turn;
   end Place;

   function Fit
     (Page : Pdflib.Pages.Page_Descriptor; Turn : Rotation; Width, Height : Positive;
      Width_Only : Boolean := False) return Zoom
   is
      W : constant Long_Float := (if Turn in 0 | 180 then Page.Width else Page.Height);
      H : constant Long_Float := (if Turn in 0 | 180 then Page.Height else Page.Width);
      X : constant Long_Float := Long_Float (Width) * 0.75 / W;
      Y : constant Long_Float := Long_Float (Height) * 0.75 / H;
   begin
      return Long_Float'Max (Zoom'First, Long_Float'Min (Zoom'Last,
                             (if Width_Only then X else Long_Float'Min (X, Y))));
   end Fit;

   function Forward (Item : Placement; Value : Pdflib.Geometry.Point) return Pdflib.Geometry.Point is
      P : constant Point := Apply (Item.Device, Value);
   begin
      return (P.X + Item.Origin.X, P.Y + Item.Origin.Y);
   end Forward;

   function Inverse (Item : Placement; Value : Pdflib.Geometry.Point) return Pdflib.Geometry.Point is
     (Apply (Item.Back, (Value.X - Item.Origin.X, Value.Y - Item.Origin.Y)));

   procedure Anchor (Item : in out Placement; Canonical, Target : Pdflib.Geometry.Point) is
      P : constant Point := Apply (Item.Device, Canonical);
   begin
      Item.Origin := (Target.X - P.X, Target.Y - P.Y);
   end Anchor;

   function Tile (Item : Placement; Column, Row : Natural) return Pdflib.Rendering.Pixel_Rectangle is
   begin
      if Item.Width = 0 or else Item.Height = 0 or else Column > (Item.Width - 1) / 512
        or else Row > (Item.Height - 1) / 512
      then
         return (others => <>);
      end if;
      return (Column * 512, Row * 512, Natural'Min (512, Item.Width - Column * 512),
              Natural'Min (512, Item.Height - Row * 512));
   end Tile;

   procedure Reset (Index : in out Page_Index) is
   begin
      Index.Rows.Clear;
   end Reset;

   function Height (Index : Page_Index) return Long_Long_Integer is
     (if Index.Rows.Is_Empty then 0 else Index.Rows.Last_Element.Past);

   procedure Append (Index : in out Page_Index; Item : Placement; Gap : Natural; Result : out Pdflib.Status) is
      Top : constant Long_Long_Integer := Height (Index) + Long_Long_Integer (Gap);
   begin
      if Index.Rows.Last_Index >= 50_000 then
         Result := Resource_Limit_Exceeded;
      elsif Item.Height = 0 or else Item.Width = 0 then
         Result := Invalid_Argument;
      else
         Index.Rows.Append (Extent'(Top, Top + Long_Long_Integer (Item.Height), Item.Width));
         Result := Success;
      end if;
   end Append;

   function Locate (Index : Page_Index; Y : Long_Long_Integer) return Natural is
      L : Positive := 1;
      R : Positive := Index.Rows.Last_Index + 1;
   begin
      while L < R loop
         declare
            M : constant Positive := (L + R) / 2;
         begin
            if Index.Rows (M).Past <= Y then
               L := M + 1;
            else
               R := M;
            end if;
         end;
      end loop;
      return (if L <= Index.Rows.Last_Index then L else 0);
   end Locate;

   function Origin
     (Index : Page_Index; Page, Width : Positive; Scroll : Long_Long_Integer) return Pdflib.Geometry.Point
   is
      Row : constant Extent := Index.Rows (Page);
   begin
      return (Long_Float (Integer'Max (0, Width - Row.Width) / 2), Long_Float (Row.Top) - Long_Float (Scroll));
   end Origin;
   --  The logarithm of the most zoom over the least, which a slider's track spans.
   function Zoom_Span return Long_Float is
     (Ada.Numerics.Long_Elementary_Functions.Log (Zoom'Last / Zoom'First));

   function Slider_Offset (Factor : Zoom; Span : Natural) return Natural is
     (Natural (Long_Float'Rounding
        (Long_Float (Span) * Ada.Numerics.Long_Elementary_Functions.Log (Factor / Zoom'First) / Zoom_Span)));

   function Slider_Zoom (Offset : Integer; Span : Positive) return Zoom is
      Along : constant Long_Float :=
        Long_Float'Max (0.0, Long_Float'Min (1.0, Long_Float (Offset) / Long_Float (Span)));
      Exact : constant Long_Float := Zoom'First * Ada.Numerics.Long_Elementary_Functions.Exp (Along * Zoom_Span);
   begin
      return Long_Float'Max (Zoom'First, Long_Float'Min (Zoom'Last, Long_Float'Rounding (Exact * 100.0) / 100.0));
   end Slider_Zoom;
end Viewer_Layout;
