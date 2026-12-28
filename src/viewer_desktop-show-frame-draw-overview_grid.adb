separate (Viewer_Desktop.Show.Frame.Draw)
procedure Overview_Grid is
   Columns : constant Positive := Grid_Columns;
   Rows : constant Positive := Grid_Rows;
   Left : constant Natural := Grid_Left;
   Last_Row : constant Natural := (Info.Pages - 1) / Columns;
   --  A ring two pixels wide round a cell, as a focused field has.
   procedure Ring (X, Y, DX, DY : Natural) is
   begin
      Rect (X, Y, DX, 2, Selection_Color);
      Rect (X, Y + DY - 2, DX, 2, Selection_Color);
      Rect (X, Y, 2, DY, Selection_Color);
      Rect (X + DX - 2, Y, 2, DY, Selection_Color);
   end Ring;
begin
   Rect (0, Top, Width, CH, Pane_Color);
   Label (12, Top + 10, Width - 24, Text ("show_overview") & "   " & Text ("overview_hint"));
   if Info.Pages = 0 then
      return;
   end if;
   Tab.Grid_Top := Natural'Min (Tab.Grid_Top, Natural'Max (0, Last_Row - Rows + 1));
   Tab.Grid_Pick := Natural'Max (1, Natural'Min (Tab.Grid_Pick, Info.Pages));
   for Row in 0 .. Rows - 1 loop
      for Column in 0 .. Columns - 1 loop
         declare
            Place : constant Positive := (Tab.Grid_Top + Row) * Columns + Column + 1;
            X : constant Natural := Left + Column * Grid_Cell;
            Y : constant Natural := Top + 44 + Row * (Grid_Cell + 6);
         begin
            exit when Place > Info.Pages;
            declare
               I : constant Positive := Shown (Tab, Place, Info.Pages);
            begin
               if I = Tab.Page then
                  Rect (X + 4, Y - 4, Grid_Cell - 8, Grid_Cell, Selected_Item_Color);
               elsif Under_Pointer (X + 4, Y - 4, Grid_Cell - 8, Grid_Cell) then
                  Rect (X + 4, Y - 4, Grid_Cell - 8, Grid_Cell, Hover_Color);
               end if;
               if Place = Tab.Grid_Pick then
                  Ring (X + 4, Y - 4, Grid_Cell - 8, Grid_Cell);
               end if;
               Thumb_Cell (Place, I, X + 12, Y, Grid_Edge, 0, Width, Grid_Edge);
               Label (X + 12, Y + Grid_Edge + 2, Grid_Edge,
                      Text ("page") & I'Image & (if Tab.Left_Out.Contains (I) then "  " & Text ("left_out") else "")
                      & (if Tab.Blanks.Contains (I) then "  +" & Ada.Strings.Fixed.Trim
                           (Tab.Blanks.Element (I)'Image, Ada.Strings.Left) & " " & Text ("blank") else ""));
            end;
         end;
      end loop;
   end loop;
end Overview_Grid;
