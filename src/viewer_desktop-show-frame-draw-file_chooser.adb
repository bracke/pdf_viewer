with Guikit.Item_Grid;
with Guikit.Layout;
with Guikit.Utf8;
with Guikit.Widgets;
with Hostkit.Path_Text;
with Viewer_Icons;
separate (Viewer_Desktop.Show.Frame.Draw)
procedure File_Chooser is
   package Grid renames Guikit.Item_Grid;
   Line : constant := Chooser_Line;
   Rows : constant Positive := Chooser_Rows (Height);
   Step : constant Positive := Chooser_Step;
   Bar_W : constant Natural := Guikit.Layout.Scrollbar_Width (Line);
   Total : constant Natural := Natural (Folder.Names.Length);
   Scrolls : constant Boolean := Total > Rows;
   List_W : constant Natural := Integer'Max (1, Width - 24 - (if Scrolls then Bar_W else 0));
   Box_W : constant Natural := Integer'Max (1, Width - 24);
   procedure Border (X, Y, DX, DY : Natural; Color : Render_Color) is
   begin
      Rect (X, Y, DX, 1, Color);
      Rect (X, Y + DY - 1, DX, 1, Color);
      Rect (X, Y, 1, DY, Color);
      Rect (X + DX - 1, Y, 1, DY, Color);
   end Border;
   Ellipsis : constant String := Character'Val (16#E2#) & Character'Val (16#80#) & Character'Val (16#A6#);
   function Room (Name : String) return Natural is (Guikit.Utf8.Display_Units (Name) * 9 + 12);

   --  One breadcrumb at X: a folder of the path, a button for the folder it names, with a box while pointed at.
   procedure Crumb (X : in out Natural; Name, Path : String; Clickable : Boolean) is
      W : constant Natural := Natural'Min (Room (Name), Integer'Max (0, 12 + Box_W - X));
   begin
      if Clickable and then Under_Pointer (X, Chooser_Path_Y, W, Chooser_Path_H) then
         Border (X, Chooser_Path_Y, W, Chooser_Path_H, Hover_Color);
      end if;
      Grid.Draw_Fitted_Text (Labels, Width, Height, X + 6, Chooser_Path_Y + 4, Integer'Max (0, W - 12), Line,
                             To_Unbounded_String (Name), (if Clickable then Text_Color else Muted_Text_Color), Line);
      if Clickable then
         Pane_Nodes.Append (Accessibility_Node'(Role => Role_Button, X => X, Y => Chooser_Path_Y, Width => W,
                                                Height => Chooser_Path_H, Name => To_Unbounded_String (Name),
                                                Description => To_Unbounded_String (Path), others => <>));
      end if;
      X := X + W;
   end Crumb;
   --  A small chevron after a breadcrumb, pointing along the path, as Files draws it.
   procedure Chevron (X : in out Natural) is
      Mid_X : constant Float := Float (X) + 7.0;
      Mid_Y : constant Float := Float (Chooser_Path_Y) + Float (Chooser_Path_H) / 2.0;
      Half : constant Float := Float (Line) * 0.22;
      Depth : constant Float := Float (Line) * 0.20;
      Stroke : constant Float := Float'Max (1.5, Float (Line) * 0.09);
      Left : constant Float := Mid_X - (Depth + Stroke) / 2.0;
      Tip : constant Float := Left + Depth;
   begin
      for Side in -1 .. 1 loop
         if Side /= 0 then
            declare
               End_Y : constant Float := Mid_Y + Float (Side) * Half;
            begin
               Shapes.Append (Triangle_Command'(Left, End_Y, Left + Stroke, End_Y, Tip + Stroke, Mid_Y,
                                                Muted_Text_Color));
               Shapes.Append (Triangle_Command'(Left, End_Y, Tip + Stroke, Mid_Y, Tip, Mid_Y, Muted_Text_Color));
            end;
         end if;
      end loop;
      X := X + 14;
   end Chevron;

   --  The folder's path as breadcrumbs, in a field across the top; when they do not fit, the first ones give way
   --  to an ellipsis.
   procedure Path_Bar is
      Path : constant String := To_String (Folder.Folder);
      Root : constant Natural := Hostkit.Path_Text.Root_Length (Path);
      type Span is record
         First, Last : Natural := 0;
      end record;
      Spans : array (1 .. 128) of Span;
      Count : Natural := 0;
      Start : Natural := 0;
      X : Natural := 16;
      Used : Natural := 0;
   begin
      Rect (12, Chooser_Path_Y, Box_W, Chooser_Path_H, Input_Color);
      Border (12, Chooser_Path_Y, Box_W, Chooser_Path_H, Border_Color);
      if Browsing then
         Label (22, Chooser_Path_Y + 4, Box_W - 20, Text ("loading"), Muted_Text_Color);
         return;
      end if;
      if Root > 0 then
         Count := 1;
         Spans (1) := (Path'First, Path'First + Root - 1);
      end if;
      for I in Path'First + Root .. Path'Last loop
         if Path (I) not in '/' | '\' and then Count < Spans'Last then
            if I = Path'First + Root or else Path (I - 1) in '/' | '\' then
               Count := Count + 1;
               Spans (Count).First := I;
            end if;
            Spans (Count).Last := I;
         end if;
      end loop;
      Start := Count;
      for I in reverse 1 .. Count loop
         Used := Used + Room (Path (Spans (I).First .. Spans (I).Last)) + 14;
         exit when Used + Room (Ellipsis) + 14 > Box_W - 8 and then I < Count;
         Start := I;
      end loop;
      if Start > 1 then
         Crumb (X, Ellipsis, "", False);
         Chevron (X);
      end if;
      for I in Start .. Count loop
         Crumb (X, Path (Spans (I).First .. Spans (I).Last), Path (Path'First .. Spans (I).Last), True);
         if I < Count then
            Chevron (X);
         end if;
      end loop;
   end Path_Bar;

   function Shown_Name (Name : String) return String is
     (if Name = "../" then ".." elsif Name (Name'Last) = '/' then Name (Name'First .. Name'Last - 1) else Name);
   --  One entry's row in its cell, as Files' list draws it: the chosen one selected, the one pointed at lit, every
   --  other one shaded; Files' icon for a folder, a PDF or the parent folder; and the name.
   procedure Entry_Row (Cell : Grid.Item_Layout) is
      I : constant Positive := Cell.Visible_Index;
      Name : constant String := Folder.Names (I);
      Parent : constant Boolean := Name = "../";
      Inside : constant Boolean := Name (Name'Last) = '/';
      Shown : constant String := Shown_Name (Name);
   begin
      Grid.Draw_Item_Background
        (Background, Width, Height, Cell,
         (if I = Folder.Selected then Grid.Selected
          elsif Under_Pointer (Cell.X, Cell.Y, Cell.Width, Cell.Height) then Grid.Hovered
          elsif I mod 2 = 0 then Grid.Alternate else Grid.No_Background), Line);
      Viewer_Icons.Draw
        (Shapes, Viewer_Icons.Shape (if Parent then "parent" elsif Inside then "folder" else "pdf"),
         Cell.Icon_X, Cell.Icon_Y, Cell.Icon_Size,
         (if Parent then [others => Muted_Text_Color]
          elsif Inside then [Icon_Asset_Base => Icon_Folder_Color, Icon_Asset_Accent => Icon_Folder_Back_Color,
                             Icon_Asset_Border => Icon_Folder_Paper_Color, Icon_Asset_Muted => Muted_Text_Color]
          else [Icon_Asset_Base => Icon_Document_Color, Icon_Asset_Accent => Accent_Red_Color,
                Icon_Asset_Border => Main_Color, Icon_Asset_Muted => Muted_Text_Color]));
      Grid.Draw_Fitted_Text (Labels, Width, Height, Cell.Text_X, Cell.Text_Y, Cell.Text_Width, Line,
                             To_Unbounded_String (Shown), Text_Color, Line);
      Pane_Nodes.Append (Accessibility_Node'(Role => Role_List_Item, X => Cell.X, Y => Cell.Y,
                                             Width => Cell.Width, Height => Cell.Height,
                                             Name => To_Unbounded_String (Shown),
                                             Selected => I = Folder.Selected, others => <>));
   end Entry_Row;
   --  The rows that fit, from the one that keeps the chosen entry in sight, and a scrollbar when not all fit.
   procedure Entry_Rows is
      First : constant Positive := Viewer_Chooser.First (Folder, Rows);
      Items : Grid.Layout_Item_Vectors.Vector;
      Columns : Grid.Detail_Column_Bounds := [others => (0, 0)];
   begin
      Columns (Grid.Name_Column) := (12, List_W);
      for I in First .. Natural'Min (Total, First + Rows - 1) loop
         Items.Append (Grid.Layout_Item'(Visible_Index => I, Group_Header => False,
                                         Label => To_Unbounded_String (Shown_Name (Folder.Names (I)))));
      end loop;
      for Cell of Grid.Calculate_Layout (Items, Grid.Details, 12, Chooser_Rows_Y, List_W, Rows * Step, Columns, 0,
                                         Line)
      loop
         if Cell.Visible_Index in 1 .. Total then
            Entry_Row (Cell);
         end if;
      end loop;
      if Scrolls then
         Guikit.Widgets.Draw_Scrollbar
           (Rectangles => Background, Clip_Width => Width, Clip_Height => Height, Track_X => 12 + List_W,
            Track_Y => Chooser_Rows_Y, Track_Length => Rows * Step,
            Thumb => Guikit.Layout.Calculate_Scrollbar_Thumb
              (Track_Length => Rows * Step, Visible_Amount => Rows, Total_Amount => Total,
               Scroll_Position => Natural'Min (First - 1, Total - Rows), Max_Scroll => Total - Rows,
               Min_Length => Guikit.Layout.Scrollbar_Min_Thumb (Line)),
            Line_Height => Line, Room => Bar_W);
      end if;
   end Entry_Rows;
begin
   Pane_Nodes.Clear;
   Path_Bar;
   if Browsing then
      return;
   elsif Folder.Failed then
      Label (18, Chooser_Rows_Y + 4, Width - 36, Text ("io_failure"), Error_Text_Color);
   elsif Folder.Names.Is_Empty then
      Label (18, Chooser_Rows_Y + 4, Width - 36, Text ("empty_list"), Muted_Text_Color);
   else
      Entry_Rows;
      if Folder.Partial then
         Label (18, Height - 32 - 26, Width - 36, Text ("partial"), Muted_Text_Color);
      end if;
   end if;
end File_Chooser;
