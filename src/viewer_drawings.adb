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
      Item.Points.Clear;
      Item.Points.Append (At_Point);
      if Item.Tool /= Viewer_State.Ink then
         Item.Points.Append (At_Point);
      end if;
      Item.Page := Page;
   end Press;

   procedure Drag (Item : in out Draft; At_Point : Point; Spacing : Long_Float := 1.0) is
   begin
      if Item.Page = 0 or else Item.Points.Is_Empty then
         return;
      elsif Item.Tool /= Viewer_State.Ink then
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
      Result := (Kind => Item.Tool, Color => Item.Color, Width => Item.Width, others => <>);
      Ready := False;
      if Item.Page = 0 or else Item.Points.Is_Empty then
         Item.Page := 0;
         return;
      end if;
      Drag (Item, At_Point);
      Result.Page := Item.Page;
      Result.Anchor := Item.Points.First_Element;
      Result.Strokes.Append (Item.Points);
      Ready := (if Item.Tool = Viewer_State.Ink then Item.Points.Last_Index >= 2
                elsif Item.Tool in Viewer_State.Line | Viewer_State.Arrow
                then abs (Item.Points (1).X - Item.Points (2).X) + abs (Item.Points (1).Y - Item.Points (2).Y) >= 1.0
                else abs (Item.Points (1).X - Item.Points (2).X) >= 1.0
                  and then abs (Item.Points (1).Y - Item.Points (2).Y) >= 1.0);
      Item.Page := 0;
   end Release;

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
      elsif Kind = Viewer_State.Ink then
         for S of Strokes loop
            if S.Last_Index >= 2 then
               Ink_Line (S);
            end if;
         end loop;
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
end Viewer_Drawings;
