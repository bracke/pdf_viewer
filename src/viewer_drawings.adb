with Ada.Numerics.Long_Elementary_Functions;
with Pdflib.Text;
with Viewer_Measure;
package body Viewer_Drawings is
   use Pdflib.Geometry;
   use type Viewer_State.Mark_Kind;
   package Math renames Ada.Numerics.Long_Elementary_Functions;

   --  Segments of an ellipse outline.
   Segments : constant := 32;

   --  The outer points of an arrowhead at To: sides three widths and four points long, half a radian off.
   function Head (From, To : Point; Width : Long_Float) return Pdflib.Text.Quad is
      DX : constant Long_Float := To.X - From.X;
      DY : constant Long_Float := To.Y - From.Y;
      Span : constant Long_Float := Long_Float'Max (1.0E-9, Math.Sqrt (DX * DX + DY * DY));
      Along : constant Long_Float := (3.0 * Width + 4.0) * Math.Cos (0.5) / Span;
      Across : constant Long_Float := (3.0 * Width + 4.0) * Math.Sin (0.5) / Span;
   begin
      return [(To.X - Along * DX - Across * DY, To.Y - Along * DY + Across * DX),
              (To.X - Along * DX + Across * DY, To.Y - Along * DY - Across * DX), To, To];
   end Head;

   procedure Press (Item : in out Draft; Page : Positive; At_Point : Point) is
   begin
      if Item.Tool = Viewer_State.Polygon and then Item.Page = Page and then not Item.Points.Is_Empty then
         if Item.Points.Last_Index < Viewer_State.Most_Points then
            Item.Points.Append (At_Point);
         end if;
         return;
      end if;
      Item.Points.Clear;
      Item.Points.Append (At_Point);
      if Item.Tool not in Viewer_State.Freehand_Kind | Viewer_State.Polygon then
         Item.Points.Append (At_Point);
      end if;
      Item.Page := Page;
   end Press;

   procedure Drag (Item : in out Draft; At_Point : Point; Spacing : Long_Float := 1.0) is
   begin
      if Item.Page = 0 or else Item.Points.Is_Empty then
         return;
      elsif Item.Tool = Viewer_State.Polygon then
         Item.Points.Replace_Element (Item.Points.Last_Index, At_Point);
      elsif Item.Tool not in Viewer_State.Freehand_Kind then
         Item.Points.Replace_Element (2, At_Point);
      elsif Item.Points.Last_Index < Viewer_State.Most_Points
        and then Viewer_Measure.Distance (Item.Points.Last_Element, At_Point) >= Spacing
      then
         Item.Points.Append (At_Point);
      end if;
   end Drag;

   procedure Release
     (Item : in out Draft; At_Point : Point; Result : out Viewer_State.Mark; Ready : out Boolean)
   is
   begin
      Result := (Kind => Item.Tool, Color => Item.Color, Width => Line_Width (Item), others => <>);
      Ready := False;
      if Item.Page = 0 or else Item.Points.Is_Empty then
         Item.Page := 0;
         return;
      end if;
      Drag (Item, At_Point);
      Result.Page := Item.Page;
      Result.Anchor := Item.Points.First_Element;
      Result.Strokes.Append (Item.Points);
      Ready := (if Item.Tool in Viewer_State.Freehand_Kind then Item.Points.Last_Index >= 2
                elsif Item.Tool in Viewer_State.Line | Viewer_State.Arrow
                then abs (Item.Points (1).X - Item.Points (2).X) + abs (Item.Points (1).Y - Item.Points (2).Y) >= 1.0
                else abs (Item.Points (1).X - Item.Points (2).X) >= 1.0
                  and then abs (Item.Points (1).Y - Item.Points (2).Y) >= 1.0);
      Item.Page := 0;
   end Release;

   function Closes (Item : Draft; Page : Positive; At_Point : Point; Reach : Long_Float) return Boolean is
     (Item.Tool = Viewer_State.Polygon and then Item.Page = Page and then Item.Points.Last_Index >= 3
      and then Viewer_Measure.Distance (Item.Points.First_Element, At_Point) <= Reach);

   procedure Close_Polygon (Item : in out Draft; Result : out Viewer_State.Mark; Ready : out Boolean) is
   begin
      Result := (Kind => Viewer_State.Polygon, Color => Item.Color, Width => Item.Width, Page => Item.Box_Page,
                 others => <>);
      Ready := Item.Page /= 0 and then Item.Points.Last_Index >= 3;
      if Ready then
         Result.Page := Item.Page;
         Result.Anchor := Item.Points.First_Element;
         Result.Strokes.Append (Item.Points);
      end if;
      Item.Page := 0;
      Item.Points.Clear;
   end Close_Polygon;

   function Smoothed (Stroke : Viewer_State.Point_Lists.Vector) return Viewer_State.Point_Lists.Vector is
      function Mid (A, B : Point) return Point is ((A.X + B.X) / 2.0, (A.Y + B.Y) / 2.0);
      Result : Viewer_State.Point_Lists.Vector;
   begin
      if Stroke.Last_Index <= 2 then
         return Stroke;
      end if;
      Result.Append (Stroke.First_Element);
      Result.Append (Mid (Stroke (1), Stroke (2)));
      for I in 2 .. Stroke.Last_Index - 1 loop
         declare
            From : constant Point := Mid (Stroke (I - 1), Stroke (I));
            To : constant Point := Mid (Stroke (I), Stroke (I + 1));
            C : Point renames Stroke (I);
         begin
            for Step in 1 .. 4 loop
               declare
                  T : constant Long_Float := Long_Float (Step) / 4.0;
                  U : constant Long_Float := 1.0 - T;
               begin
                  Result.Append (Point'(U * U * From.X + 2.0 * U * T * C.X + T * T * To.X,
                                        U * U * From.Y + 2.0 * U * T * C.Y + T * T * To.Y));
               end;
            end loop;
         end;
      end loop;
      Result.Append (Stroke.Last_Element);
      return Result;
   end Smoothed;

   procedure Outline
     (Kind : Viewer_State.Drawing_Kind; Strokes : Viewer_State.Stroke_Lists.Vector; Page : Positive;
      Mapping : Viewer_Layout.Placement; Half_Width : Long_Float; Boxes : in out Viewer_Text.Regions.Vector;
      Room : Natural; Width : Long_Float := 2.0)
   is
      Added : Natural := 0;
      procedure Line (From, To : Point) is
      begin
         if Added < Room then
            Boxes.Append (Viewer_Text.Region'(Page, Viewer_Measure.Bar (Mapping, From, To, Half_Width)));
            Added := Added + 1;
         end if;
      end Line;
      --  Ink skips points closer than a bar's width on screen.
      procedure Ink_Line (S : Viewer_State.Point_Lists.Vector) is
         Last : Point := S.First_Element;
      begin
         for I in 2 .. S.Last_Index loop
            declare
               A : constant Point := Viewer_Layout.Forward (Mapping, Last);
               B : constant Point := Viewer_Layout.Forward (Mapping, S (I));
            begin
               if I = S.Last_Index or else Math.Sqrt ((B.X - A.X) ** 2 + (B.Y - A.Y) ** 2) >= 2.0 * Half_Width then
                  Line (Last, S (I));
                  Last := S (I);
               end if;
            end;
         end loop;
      end Ink_Line;
   begin
      if Strokes.Is_Empty or else Strokes.First_Element.Last_Index < 2 then
         return;
      elsif Kind in Viewer_State.Freehand_Kind then
         for S of Strokes loop
            if S.Last_Index >= 2 then
               Ink_Line (Smoothed (S));
            end if;
         end loop;
         return;
      elsif Kind = Viewer_State.Polygon then
         Ink_Line (Strokes (1));
         if Strokes (1).Last_Index >= 3 then
            Line (Strokes (1).Last_Element, Strokes (1).First_Element);
         end if;
         return;
      end if;
      declare
         A : constant Point := Strokes (1) (1);
         B : constant Point := Strokes (1) (2);
      begin
         if Kind in Viewer_State.Line | Viewer_State.Arrow then
            Line (A, B);
            if Kind = Viewer_State.Arrow then
               declare
                  Ends : constant Pdflib.Text.Quad := Head (A, B, Width);
               begin
                  Line (Ends (1), B);
                  Line (Ends (2), B);
               end;
            end if;
         elsif Kind = Viewer_State.Ellipse then
            for I in 0 .. Segments - 1 loop
               declare
                  function On (Step : Natural) return Point is
                    (((A.X + B.X) / 2.0 + (B.X - A.X) / 2.0 * Math.Cos (Long_Float (Step) * 2.0 * Ada.Numerics.Pi
                                                                           / Long_Float (Segments)),
                      (A.Y + B.Y) / 2.0 + (B.Y - A.Y) / 2.0 * Math.Sin (Long_Float (Step) * 2.0 * Ada.Numerics.Pi
                                                                           / Long_Float (Segments))));
               begin
                  Line (On (I), On (I + 1));
               end;
            end loop;
         else
            Line ((A.X, A.Y), (B.X, A.Y));
            Line ((B.X, A.Y), (B.X, B.Y));
            Line ((B.X, B.Y), (A.X, B.Y));
            Line ((A.X, B.Y), (A.X, A.Y));
         end if;
      end;
   end Outline;
   function Extent (Item : Viewer_State.Mark) return Rectangle is
      Low : Point := Item.Strokes (1) (1);
      High : Point := Low;
   begin
      for S of Item.Strokes loop
         for P of S loop
            Low := (Long_Float'Min (Low.X, P.X), Long_Float'Min (Low.Y, P.Y));
            High := (Long_Float'Max (High.X, P.X), Long_Float'Max (High.Y, P.Y));
         end loop;
      end loop;
      return (Low, High);
   end Extent;

   --  A corner of a rectangle, in the order of Grip.
   function Corner_Of (Box : Rectangle; Which : Corner) return Point is
     (case Which is
         when Lower_Left => Box.Lower_Left, when Upper_Right => Box.Upper_Right,
         when Lower_Right => (Box.Upper_Right.X, Box.Lower_Left.Y),
         when Upper_Left => (Box.Lower_Left.X, Box.Upper_Right.Y));

   --  The corner across from another.
   function Opposite (Which : Corner) return Corner is
     (case Which is
         when Lower_Left => Upper_Right, when Upper_Right => Lower_Left,
         when Lower_Right => Upper_Left, when Upper_Left => Lower_Right);

   --  A side of Box within Reach of At_Point, else Inside when it is within Box widened by Reach, else None.
   function Side_At (Box : Rectangle; At_Point : Point; Reach : Long_Float) return Grip is
      Across : constant Boolean := At_Point.X in Box.Lower_Left.X .. Box.Upper_Right.X;
      Up : constant Boolean := At_Point.Y in Box.Lower_Left.Y .. Box.Upper_Right.Y;
   begin
      if Across and then abs (At_Point.Y - Box.Lower_Left.Y) <= Reach then
         return Bottom_Side;
      elsif Across and then abs (At_Point.Y - Box.Upper_Right.Y) <= Reach then
         return Top_Side;
      elsif Up and then abs (At_Point.X - Box.Lower_Left.X) <= Reach then
         return Left_Side;
      elsif Up and then abs (At_Point.X - Box.Upper_Right.X) <= Reach then
         return Right_Side;
      end if;
      return (if At_Point.X in Box.Lower_Left.X - Reach .. Box.Upper_Right.X + Reach
                and then At_Point.Y in Box.Lower_Left.Y - Reach .. Box.Upper_Right.Y + Reach
              then Inside else None);
   end Side_At;

   function Grip_At (Item : Viewer_State.Mark; At_Point : Point; Reach : Long_Float) return Grip is
      Box : Rectangle;
   begin
      if Item.Kind not in Viewer_State.Drawing_Kind or else Item.Strokes.Is_Empty
        or else Item.Strokes (1).Is_Empty
      then
         return None;
      end if;
      Box := Extent (Item);
      for C in Corner loop
         if Viewer_Measure.Distance (Corner_Of (Box, C), At_Point) <= Reach then
            return C;
         end if;
      end loop;
      return Side_At (Box, At_Point, Reach);
   end Grip_At;

   function Drawing_At
     (Marks : Viewer_State.Marks.Vector; Page : Positive; At_Point : Point; Reach : Long_Float) return Natural
   is
   begin
      for I in reverse 1 .. Marks.Last_Index loop
         if Marks (I).Page = Page and then Grip_At (Marks (I), At_Point, Reach) /= None then
            return I;
         end if;
      end loop;
      return 0;
   end Drawing_At;

   function Adjusted (Item : Viewer_State.Mark; Held : Grip; From, To : Point) return Viewer_State.Mark is
      Result : Viewer_State.Mark := Item;
      Box : constant Rectangle := Extent (Item);
      --  Map one axis so Old_Low stays and Old_End moves to New_End, keeping at least a point across.
      function Scaled (Value, Fixed, Old_End, New_End : Long_Float) return Long_Float is
         Old_Span : constant Long_Float := Old_End - Fixed;
         New_Span : Long_Float := New_End - Fixed;
      begin
         if abs Old_Span < 1.0 then
            return Value;
         elsif abs New_Span < 1.0 then
            New_Span := (if New_Span < 0.0 then -1.0 else 1.0);
         end if;
         return Fixed + (Value - Fixed) * New_Span / Old_Span;
      end Scaled;
      DX : constant Long_Float := To.X - From.X;
      DY : constant Long_Float := To.Y - From.Y;
      L : constant Long_Float := Box.Lower_Left.X;
      B : constant Long_Float := Box.Lower_Left.Y;
      R : constant Long_Float := Box.Upper_Right.X;
      T : constant Long_Float := Box.Upper_Right.Y;
      function Moved (P : Point) return Point is
        (case Held is
            when None | Inside => (P.X + DX, P.Y + DY),
            when Corner => (Scaled (P.X, Corner_Of (Box, Opposite (Held)).X, Corner_Of (Box, Held).X,
                                    Corner_Of (Box, Held).X + DX),
                            Scaled (P.Y, Corner_Of (Box, Opposite (Held)).Y, Corner_Of (Box, Held).Y,
                                    Corner_Of (Box, Held).Y + DY)),
            when Left_Side => (Scaled (P.X, R, L, L + DX), P.Y),
            when Right_Side => (Scaled (P.X, L, R, R + DX), P.Y),
            when Bottom_Side => (P.X, Scaled (P.Y, T, B, B + DY)),
            when Top_Side => (P.X, Scaled (P.Y, B, T, T + DY)));
   begin
      if Held = None then
         return Item;
      end if;
      for S of Result.Strokes loop
         for P of S loop
            P := Moved (P);
         end loop;
      end loop;
      Result.Anchor := Moved (Item.Anchor);
      return Result;
   end Adjusted;

   function Wrap (Value : String; Columns : Positive) return Line_Lists.Vector is
      Result : Line_Lists.Vector;
      Start : Positive := Value'First;
      --  Characters in Value (A .. B): bytes that do not continue a UTF-8 sequence.
      function Count (A, B : Integer) return Natural is
        (if B < A then 0
         else [for I in A .. B => (if Character'Pos (Value (I)) in 16#80# .. 16#BF# then 0 else 1)]'Reduce ("+", 0));
   begin
      while Start <= Value'Last loop
         declare
            Stop : Natural := Start - 1;
            Space : Natural := 0;
         begin
            --  Take characters while they fit and no line end comes.
            while Stop < Value'Last and then Value (Stop + 1) /= ASCII.LF
              and then (Count (Start, Stop + 1) <= Columns
                        or else Character'Pos (Value (Stop + 1)) in 16#80# .. 16#BF#)
            loop
               Stop := Stop + 1;
               if Value (Stop) = ' ' then
                  Space := Stop;
               end if;
            end loop;
            if Stop < Value'Last and then Value (Stop + 1) /= ASCII.LF and then Value (Stop + 1) /= ' '
              and then Space > Start
            then
               Stop := Space;
            end if;
            Result.Append (Value (Start .. (if Stop > Start and then Value (Stop) = ' ' then Stop - 1 else Stop)));
            Start := Stop + 1;
            if Start <= Value'Last and then Value (Start) in ASCII.LF | ' ' then
               Start := Start + 1;
            end if;
         end;
      end loop;
      return Result;
   end Wrap;
end Viewer_Drawings;
