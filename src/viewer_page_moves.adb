with Viewer_Text;

package body Viewer_Page_Moves is

   package Geo renames Pdflib.Geometry;

   function Moved
     (Value : Viewer_State.Snapshot; Pages : Pdflib.Page_Copies.Choice_Vectors.Vector; Old_Out, New_In : Spaces;
      Digest : String) return Viewer_State.Snapshot
   is
      --  The new number of each old page, or 0 for a page left out.
      Place : array (Old_Out'Range) of Natural := [others => 0];
      Result : Viewer_State.Snapshot := Value;

      function Kept (Page : Positive) return Boolean is (Page in Place'Range and then Place (Page) /= 0);
      --  Through default user space, from Page's old canonical space to its new one.
      function Move (Page : Positive; P : Geo.Point) return Geo.Point is
        (Geo.Apply (New_In (Place (Page)), Geo.Apply (Old_Out (Page), P)));
      function Move (Page : Positive; R : Geo.Rectangle) return Geo.Rectangle is
        (Geo.Transform_Bounds (Geo.Multiply (Old_Out (Page), New_In (Place (Page))), R));

      --  M on its new page, or False when its page or every one of its regions was left out.
      function Carry (M : in out Viewer_State.Mark) return Boolean is
         Regions : constant Viewer_Text.Regions.Vector := M.Boxes;
      begin
         if not Kept (M.Page) then
            return False;
         end if;
         M.Boxes.Clear;
         for R of Regions loop
            if Kept (R.Page) then
               M.Boxes.Append
                 (Viewer_Text.Region'(Page => Place (R.Page), Box => [for P of R.Box => Move (R.Page, P)]));
            end if;
         end loop;
         if M.Boxes.Is_Empty and then not Regions.Is_Empty then
            return False;
         end if;
         M.Anchor := Move (M.Page, M.Anchor);
         for S of M.Strokes loop
            for P of S loop
               P := Move (M.Page, P);
            end loop;
         end loop;
         M.Page := Place (M.Page);
         return True;
      end Carry;
   begin
      for I in 1 .. Natural (Pages.Length) loop
         if not Pages (I).Blank and then Pages (I).Page in Place'Range then
            Place (Pages (I).Page) := I;
         end if;
      end loop;
      Result.Entries.Clear;
      for M of Value.Entries loop
         declare
            Item : Viewer_State.Mark := M;
         begin
            if Carry (Item) then
               Result.Entries.Append (Item);
            end if;
         end;
      end loop;
      Result.Changes.Clear;
      for C of Value.Changes loop
         if Kept (C.Page) then
            declare
               Item : Viewer_State.Annotation_Change := C;
            begin
               Item.Bounds := Move (C.Page, C.Bounds);
               Item.Frame := Move (C.Page, C.Frame);
               Item.Page := Place (C.Page);
               Result.Changes.Append (Item);
            end;
         end if;
      end loop;
      Result.Crops.Clear;
      Result.Undo.Clear;
      Result.Redo.Clear;
      Result.Place := (others => <>);
      Result.Revision := 0;
      Result.Saved := 0;
      Result.Digest := Digest;
      Result.Pages := Natural (Pages.Length);
      Result.Rebuilt := False;
      return Result;
   end Moved;

end Viewer_Page_Moves;
