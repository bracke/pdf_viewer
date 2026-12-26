separate (Viewer_Desktop.Show.Handle)
procedure Draw_Input is
   Pointer : constant Geometry.Point := (Long_Float (Page_X), Long_Float (Y));
   S : Record_State renames States (Tab.Slot);

   --  The pointer on the page the drag is on.
   function At_Point return Geometry.Point is (Inverse (Pen.Mapping, Pointer));

   --  A distance of some framebuffer pixels on that page, in canonical units.
   function Units (Pixels : Long_Float) return Long_Float is
     (Viewer_Measure.Distance (At_Point, Inverse (Pen.Mapping, (Pointer.X + Pixels, Pointer.Y))));

   --  Whether the mark being adjusted is still a drawing in the list.
   function Holding return Boolean is
     (Pen.Chosen in 1 .. S.Data.Entries.Last_Index and then S.Data.Entries (Pen.Chosen).Kind in Local.Drawing_Kind);

   --  The page under the pointer in the last frame, with its placement.
   procedure Find_Page (Page : out Natural) is
   begin
      Page := 0;
      for I in 1 .. Visible_Count loop
         declare
            V : Visible_Page renames Visible (I);
            P : Placement renames V.Mapping;
         begin
            if V.Id = Tab.Id and then Pointer.X in P.Origin.X .. P.Origin.X + Long_Float (P.Width)
              and then Pointer.Y in P.Origin.Y .. P.Origin.Y + Long_Float (P.Height)
            then
               Page := V.Page;
               Pen.Mapping := P;
               return;
            end if;
         end;
      end loop;
   end Find_Page;

   --  Keep a new drawing, or ask for a text box's text.
   procedure Keep (M : Local.Mark; Ready : Boolean) is
   begin
      if not Ready then
         Message := To_Unbounded_String (Text ("draw_hint_" & Ada.Characters.Handling.To_Lower (Pen.Tool'Image)));
      elsif Pen.Tool in Local.Text_Box | Local.Stamp then
         Pen.Box_Page := M.Page;
         Execute (Add_Note);
         Pen.Boxing := Dialog = Edit_Note;
         if Pen.Boxing and then Pen.Tool = Local.Stamp then
            Field := Wide.To_Unbounded_Wide_Wide_String
              (UTF.Decode (if Length (Pen.Stamp_Text) > 0 then To_String (Pen.Stamp_Text) else Text ("stamp_default")));
            Caret := Wide.Length (Field);
            Origin := 0;
         end if;
      elsif Local.Put (S.Data, M) then
         S.Due := Time_First;
         Message := To_Unbounded_String (Text ("mark_added"));
      else
         Message := To_Unbounded_String (Text ("limit"));
      end if;
   end Keep;

   --  Keep the polygon being drawn.
   procedure Close is
      M : Local.Mark;
      Ready : Boolean;
   begin
      Viewer_Drawings.Close_Polygon (Pen, M, Ready);
      Keep (M, Ready);
   end Close;

   procedure Press is
      Page : Natural;
   begin
      Find_Page (Page);
      if Page = 0 then
         return;
      elsif Viewer_Drawings.Closes (Pen, Page, At_Point, Units (8.0)) then
         Close;
         return;
      elsif not Pen.Adjusting then
         Viewer_Drawings.Press (Pen, Page, At_Point);
         return;
      end if;
      Pen.Page := 0;
      Pen.Chosen := Viewer_Drawings.Drawing_At (S.Data.Entries, Page, At_Point, Units (6.0));
      Message := To_Unbounded_String (Text (if Pen.Chosen = 0 then "adjust_hint" else "adjust_held"));
      if Pen.Chosen > 0 then
         Pen.Held := Viewer_Drawings.Grip_At (S.Data.Entries (Pen.Chosen), At_Point, Units (6.0));
         Pen.From := At_Point;
         Pen.Moved := S.Data.Entries (Pen.Chosen);
         Pen.Page := Page;
      end if;
   end Press;

   --  Keep the moved or resized drawing.
   procedure Keep_Adjusted is
      use type Local.Mark;
   begin
      Pen.Page := 0;
      if not Holding or else Pen.Moved = S.Data.Entries (Pen.Chosen) then
         return;
      elsif Local.Put (S.Data, Pen.Moved, Pen.Chosen) then
         S.Due := Time_First;
         Message := To_Unbounded_String (Text ("drawing_changed"));
      else
         Message := To_Unbounded_String (Text ("limit"));
      end if;
   end Keep_Adjusted;

   M : Local.Mark;
   Ready : Boolean;
begin
   if Key = K.Enter then
      Close;
   elsif Key = K.Delete then
      if Holding then
         Local.Remove (S.Data, Pen.Chosen);
         S.Due := Time_First;
         Message := To_Unbounded_String (Text ("drawing_removed"));
      end if;
      Pen.Chosen := 0;
   elsif E.Click then
      Press;
   elsif Pen.Adjusting then
      if not Holding then
         Pen.Page := 0;
      elsif E.Dragging then
         --  A drag shorter than two pixels is a click that only holds the drawing.
         Pen.Moved :=
           (if Viewer_Measure.Distance (Pen.From, At_Point) < Units (2.0) then S.Data.Entries (Pen.Chosen)
            else Viewer_Drawings.Adjusted (S.Data.Entries (Pen.Chosen), Pen.Held, Pen.From, At_Point));
      else
         Keep_Adjusted;
      end if;
   elsif E.Dragging then
      Viewer_Drawings.Drag (Pen, At_Point, Units (2.0));
   elsif Pen.Tool /= Local.Polygon then
      Viewer_Drawings.Release (Pen, At_Point, M, Ready);
      Keep (M, Ready);
   end if;
end Draw_Input;
