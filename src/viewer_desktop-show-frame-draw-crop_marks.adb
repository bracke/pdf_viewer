separate (Viewer_Desktop.Show.Frame.Draw)
procedure Crop_Marks is
   procedure Bar (From, To : Geometry.Point; Tint : Viewer_Highlights.Ink := 3) is
   begin
      Local_Boxes.Append
        (VT.Region'(Page => Tab.Page, Box => Viewer_Measure.Bar (Tab.Mapping, From, To, 2.0 * Scale)));
      Tints (Local_Boxes.Last_Index) := Tint;
   end Bar;
begin
   if Tab.Mapping.Width = 0 then
      return;
   elsif (Cropping or else Redacting or else Placing or else Linking) and then Crop_Points = 1
     and then Crop_Page = Tab.Page
   then
      Bar (Crop_From, Crop_From, (if Redacting then 4 else 3));
   end if;
   --  Areas marked for redaction, in red; their corners are canonical already.
   for A of Tab.Redactions loop
      if A.Page = Tab.Page then
         declare
            L : constant Long_Float := A.Box.Lower_Left.X;
            B : constant Long_Float := A.Box.Lower_Left.Y;
            R : constant Long_Float := A.Box.Upper_Right.X;
            T : constant Long_Float := A.Box.Upper_Right.Y;
         begin
            Bar ((L, B), (R, B), 4);
            Bar ((R, B), (R, T), 4);
            Bar ((R, T), (L, T), 4);
            Bar ((L, T), (L, B), 4);
         end;
      end if;
   end loop;
   for C of Tab.Crops loop
      if C.Page = Tab.Page then
         for D of Known loop
            if D.Id = Tab.Id and then D.Document = Info.Version.Document and then D.Page.Index = Tab.Page then
               declare
                  function At_Corner (X, Y : Long_Float) return Geometry.Point is
                    (Geometry.Apply (D.Page.To_Canonical, (X, Y)));
                  L : constant Long_Float := C.Crop.Lower_Left.X;
                  B : constant Long_Float := C.Crop.Lower_Left.Y;
                  R : constant Long_Float := C.Crop.Upper_Right.X;
                  T : constant Long_Float := C.Crop.Upper_Right.Y;
               begin
                  Bar (At_Corner (L, B), At_Corner (R, B));
                  Bar (At_Corner (R, B), At_Corner (R, T));
                  Bar (At_Corner (R, T), At_Corner (L, T));
                  Bar (At_Corner (L, T), At_Corner (L, B));
               end;
            end if;
         end loop;
      end if;
   end loop;
end Crop_Marks;
