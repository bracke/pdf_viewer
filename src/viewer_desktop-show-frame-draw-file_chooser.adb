with Ada.Calendar.Formatting;
with Ada.Calendar.Time_Zones;
with Guikit.Item_Grid;
with Guikit.Layout;
with Guikit.Utf8;
with Guikit.Widgets;
with Hostkit.Path_Text;
with Viewer_Icons;
separate (Viewer_Desktop.Show.Frame.Draw)
procedure File_Chooser is
   package Grid renames Guikit.Item_Grid;
   B : constant Box := Chooser_Box (Width, Height);
   Line : constant := Chooser_Line;
   Rows : constant Positive := Chooser_Rows (Width, Height);
   Step : constant Positive := Chooser_Step;
   Bar_W : constant Natural := Guikit.Layout.Scrollbar_Width (Line);
   Total : constant Natural := Natural (Folder.Names.Length);
   Scrolls : constant Boolean := Total > Rows;
   Inner_X : constant Natural := B.X + 12;
   Inner_W : constant Natural := Integer'Max (1, B.Width - 24);
   List_W : constant Natural := Integer'Max (1, Inner_W - (if Scrolls then Bar_W else 0));
   Nav_Y : constant Natural := B.Y + Chooser_Nav_Y;
   Path_X : constant Natural := Inner_X + 3 * (Chooser_Bar_H + 4) + 8;
   Path_W : constant Natural := Integer'Max (1, Inner_X + Inner_W - Path_X);
   Head_Y : constant Natural := B.Y + Chooser_Head_Y;
   Rows_Y : constant Natural := B.Y + Chooser_Rows_Y;
   Foot_Y : constant Natural := B.Y + B.Height - Chooser_Foot_H + 12;
   Button_W : constant := 104;
   Field_W : constant Natural := Integer'Max (1, Inner_W - 2 * (Button_W + 8));
   Modified_W : constant Natural := Natural'Min (170, List_W / 4);
   Size_W : constant Natural := Natural'Min (110, List_W / 5);
   Name_W : constant Natural := Integer'Max (1, List_W - Modified_W - Size_W);
   Ellipsis : constant String := Character'Val (16#E2#) & Character'Val (16#80#) & Character'Val (16#A6#);
   High_Contrast : constant Boolean := Guikit.Draw."=" (Settings.Theme, Theme_High_Contrast);

   procedure Fill (X, Y, DX, DY : Natural; Color : Render_Color) is
   begin
      Front.Append (Rectangle_Command'(X, Y, DX, DY, Color));
   end Fill;
   procedure Border (X, Y, DX, DY : Natural; Color : Render_Color) is
   begin
      Fill (X, Y, DX, 1, Color);
      Fill (X, Y + DY - 1, DX, 1, Color);
      Fill (X, Y, 1, DY, Color);
      Fill (X + DX - 1, Y, 1, DY, Color);
   end Border;
   procedure Words (X, Y, DX : Natural; Value : String; Color : Render_Color := Text_Color) is
   begin
      Grid.Draw_Fitted_Text (Front_Labels, Width, Height, X, Y, DX, Line, To_Unbounded_String (Clean (Value)), Color,
                             Line);
   end Words;
   --  A part of the dialog, and what a screen reader hears of it.
   procedure Part
     (Kind : Chooser_Part; Role : Accessibility_Role; X, Y, DX, DY : Natural; Name : String;
      Description : String := ""; Selected : Boolean := False; Enabled : Boolean := True) is
   begin
      Pane_Nodes.Append (Accessibility_Node'(Role => Role, X => X, Y => Y, Width => DX, Height => DY,
                                             Name => To_Unbounded_String (Name),
                                             Description => To_Unbounded_String (Description),
                                             Selected => Selected, Enabled => Enabled, others => <>));
      Chooser_Parts.Append (Kind);
   end Part;
   --  An icon from guikit's atlas, over the backdrop: Files' file icons and toolbar glyphs.
   procedure Icon (Id : String; X, Y, Size : Natural; Base : Render_Color; Accent, Edge : Render_Color := Border_Color)
   is
   begin
      Front_Icons.Append
        (Icon_Command'(X => X, Y => Y, Size => Size, Icon_Id => To_Unbounded_String (Id),
                       Theme_Name => To_Unbounded_String (if High_Contrast then Viewer_Icons.High_Contrast_Theme
                                                          else ""),
                       Overlay => True, Base_Color => Icon_Rgb_For (Base, Settings.Theme),
                       Accent_Color => Icon_Rgb_For (Accent, Settings.Theme),
                       Border_Color => Icon_Rgb_For (Edge, Settings.Theme), others => <>));
   end Icon;

   --  Back, Forward and Up, as Files' toolbar draws them: a glyph, lit while pointed at, dim when there is nowhere to
   --  go.
   procedure Navigation_Buttons is
      Can : constant array (Back_Part .. Up_Part) of Boolean :=
        [not Folder.Nav.Back.Is_Empty, not Folder.Nav.Forward.Is_Empty,
         not Viewer_Chooser.Is_Root (To_String (Folder.Folder))];
      function Glyph (P : Chooser_Part) return String is
        (if P = Back_Part then Viewer_Icons.Back_Icon elsif P = Forward_Part then Viewer_Icons.Forward_Icon
         else Viewer_Icons.Parent_Icon);
      function Name (P : Chooser_Part) return String is
        (Text (if P = Back_Part then "go_back" elsif P = Forward_Part then "go_forward" else "chooser_up"));
      X : Natural := Inner_X;
   begin
      for P in Back_Part .. Up_Part loop
         if Can (P) and then not Browsing and then Under_Pointer (X, Nav_Y, Chooser_Bar_H, Chooser_Bar_H) then
            Fill (X, Nav_Y, Chooser_Bar_H, Chooser_Bar_H, Hover_Color);
         end if;
         Icon (Glyph (P), X + 6, Nav_Y + 6, Chooser_Bar_H - 12,
               (if Can (P) then Text_Color else Disabled_Text_Color));
         Part (P, Role_Button, X, Nav_Y, Chooser_Bar_H, Chooser_Bar_H, Name (P), Enabled => Can (P));
         X := X + Chooser_Bar_H + 4;
      end loop;
   end Navigation_Buttons;

   function Room (Name : String) return Natural is (Guikit.Utf8.Display_Units (Name) * 9 + 12);
   --  One breadcrumb at X: a folder of the path, a button for the folder it names, with a box while pointed at.
   procedure Crumb (X : in out Natural; Name, Path : String; Clickable : Boolean) is
      W : constant Natural := Natural'Min (Room (Name), Integer'Max (0, Path_X + Path_W - X));
   begin
      if Clickable and then Under_Pointer (X, Nav_Y, W, Chooser_Bar_H) then
         Border (X, Nav_Y, W, Chooser_Bar_H, Hover_Color);
      end if;
      Words (X + 6, Nav_Y + 4, Integer'Max (0, W - 12), Name, (if Clickable then Text_Color else Muted_Text_Color));
      if Clickable then
         Part (Crumb_Part, Role_Button, X, Nav_Y, W, Chooser_Bar_H, Name, Description => Path);
      end if;
      X := X + W;
   end Crumb;
   --  A small chevron after a breadcrumb, pointing along the path, as Files draws it.
   procedure Chevron (X : in out Natural) is
   begin
      Words (X + 1, Nav_Y + 4, 12, (if RTL then [Character'Val (16#E2#), Character'Val (16#80#), Character'Val (16#B9#)]
                                    else [Character'Val (16#E2#), Character'Val (16#80#), Character'Val (16#BA#)]),
             Muted_Text_Color);
      X := X + 14;
   end Chevron;
   --  The folder's path as breadcrumbs, in a field beside the buttons; when they do not fit, the first ones give way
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
      X : Natural := Path_X + 4;
      Used : Natural := 0;
   begin
      Fill (Path_X, Nav_Y, Path_W, Chooser_Bar_H, Input_Color);
      Border (Path_X, Nav_Y, Path_W, Chooser_Bar_H, Border_Color);
      if Browsing then
         Words (Path_X + 10, Nav_Y + 4, Path_W - 20, Text ("loading"), Muted_Text_Color);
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
         exit when Used + Room (Ellipsis) + 14 > Path_W - 8 and then I < Count;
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

   --  The column headings, as Files' Details view has them: the sorted one marked with its direction, and each a
   --  button that sorts by it.
   procedure Headings is
      use type Viewer_Chooser.Sort_Key;
      Mark : constant String :=
        (if Folder.Nav.Ascending then [Character'Val (16#E2#), Character'Val (16#96#), Character'Val (16#B2#)]
         else [Character'Val (16#E2#), Character'Val (16#96#), Character'Val (16#BC#)]);
      procedure Heading (Kind : Chooser_Part; Key : Viewer_Chooser.Sort_Key; X, W : Natural; Label : String) is
         Shown : constant String := Label & (if Folder.Nav.Key = Key then " " & Mark else "");
      begin
         if Under_Pointer (X, Head_Y, W, Chooser_Head_H) then
            Fill (X, Head_Y, W, Chooser_Head_H, Hover_Color);
         end if;
         Words (X + Grid.Column_Padding (Line), Head_Y + 3, Integer'Max (0, W - 2 * Grid.Column_Padding (Line)), Shown,
                Muted_Text_Color);
         Part (Kind, Role_Button, X, Head_Y, W, Chooser_Head_H, Shown);
      end Heading;
   begin
      Fill (Inner_X, Head_Y, List_W, Chooser_Head_H, Pane_Color);
      Border (Inner_X, Head_Y, List_W, Chooser_Head_H, Border_Color);
      Heading (Name_Head, Viewer_Chooser.By_Name, Inner_X, Name_W, Text ("chooser_name"));
      Heading (Modified_Head, Viewer_Chooser.By_Modified, Inner_X + Name_W, Modified_W, Text ("chooser_modified"));
      Heading (Size_Head, Viewer_Chooser.By_Size, Inner_X + Name_W + Modified_W, Size_W, Text ("chooser_size"));
      Fill (Inner_X + Name_W, Head_Y, 1, Chooser_Head_H, Border_Color);
      Fill (Inner_X + Name_W + Modified_W, Head_Y, 1, Chooser_Head_H, Border_Color);
      Fill (Inner_X, Head_Y + Chooser_Head_H - 2, List_W, 2, Selection_Color);
   end Headings;

   --  A size as the bottom bar gives the document's: bytes, then kilobytes, then megabytes and gigabytes.
   function Size_Text (Value : Long_Long_Integer) return String is
      function Image (N : Long_Long_Integer) return String is (Long_Long_Integer'Image (N) (2 .. N'Image'Length));
   begin
      return (if Value < 0 then ""
              elsif Value < 1_024 then Image (Value) & " B"
              elsif Value < 10 * 1_024 ** 2 then Image ((Value + 1_023) / 1_024) & " kB"
              elsif Value < 10 * 1_024 ** 3 then Image ((Value + 1_024 ** 2 - 1) / 1_024 ** 2) & " MB"
              else Image ((Value + 1_024 ** 3 - 1) / 1_024 ** 3) & " GB");
   end Size_Text;
   --  When an entry last changed, in local time, as a date and a time that read the same in every language.
   function Time_Text (Fact : Viewer_Chooser.Fact) return String is
   begin
      if not Fact.Dated then
         return "";
      end if;
      return Ada.Calendar.Formatting.Image
        (Fact.Modified, Time_Zone => Ada.Calendar.Time_Zones.UTC_Time_Offset (Fact.Modified)) (1 .. 16);
   exception
      when Ada.Calendar.Time_Zones.Unknown_Zone_Error | Ada.Calendar.Time_Error =>  --  AQ: audited. No date shown.
         return "";
   end Time_Text;

   --  One entry's row in its cell, as Files' Details view draws it: the chosen one selected, the one pointed at lit,
   --  every other one shaded; Files' icon for a folder, a PDF or the parent folder; its name, time and size.
   procedure Entry_Row (Cell : Grid.Item_Layout) is
      I : constant Positive := Cell.Visible_Index;
      Name : constant String := Folder.Names (I);
      Parent : constant Boolean := Name = "../";
      Inside : constant Boolean := Name (Name'Last) = '/';
      Shown : constant String := Viewer_Chooser.Shown_Name (Name);
      Tips : Tooltip_Command_Vectors.Vector;
   begin
      Grid.Draw_Item_Background
        (Front, Width, Height, Cell,
         (if I = Folder.Selected then Grid.Selected
          elsif Under_Pointer (Cell.X, Cell.Y, Cell.Width, Cell.Height) then Grid.Hovered
          elsif I mod 2 = 0 then Grid.Alternate else Grid.No_Background), Line);
      if Parent then
         Icon (Viewer_Icons.Parent_Icon, Cell.Icon_X, Cell.Icon_Y, Cell.Icon_Size, Muted_Text_Color);
      elsif Inside then
         Icon (Viewer_Icons.Folder_Icon, Cell.Icon_X, Cell.Icon_Y, Cell.Icon_Size, Icon_Folder_Color,
               Icon_Folder_Back_Color, Icon_Folder_Paper_Color);
      else
         Icon (Viewer_Icons.Pdf_Icon, Cell.Icon_X, Cell.Icon_Y, Cell.Icon_Size, Icon_Document_Color, Accent_Red_Color);
      end if;
      Words (Cell.Text_X, Cell.Text_Y, Cell.Text_Width, Shown);
      Grid.Draw_Details_Row
        (Front, Front_Labels, Tips, Width, Height, Cell, Line,
         Modified => To_Unbounded_String (if Parent then "" else Time_Text (Folder.Facts (I))),
         Size => To_Unbounded_String (Size_Text (Folder.Facts (I).Size)),
         Filetype => Null_Unbounded_String, Created => Null_Unbounded_String, Permissions => Null_Unbounded_String,
         Modified_Tooltip => Null_Unbounded_String, Created_Tooltip => Null_Unbounded_String,
         Dim => False, Rule => False);
      Part (Entry_Part, Role_List_Item, Cell.X, Cell.Y, Cell.Width, Cell.Height, Shown,
            Selected => I = Folder.Selected);
   end Entry_Row;
   --  The rows that fit, from the one that keeps the chosen entry in sight, and a scrollbar when not all fit.
   procedure Entry_Rows is
      First : constant Positive := Viewer_Chooser.First (Folder, Rows);
      Items : Grid.Layout_Item_Vectors.Vector;
      Columns : Grid.Detail_Column_Bounds := [others => (0, 0)];
   begin
      Columns (Grid.Name_Column) := (Inner_X, Name_W);
      Columns (Grid.Modified_Column) := (Inner_X + Name_W, Modified_W);
      Columns (Grid.Size_Column) := (Inner_X + Name_W + Modified_W, Size_W);
      for I in First .. Natural'Min (Total, First + Rows - 1) loop
         Items.Append (Grid.Layout_Item'(Visible_Index => I, Group_Header => False,
                                         Label => To_Unbounded_String (Viewer_Chooser.Shown_Name (Folder.Names (I)))));
      end loop;
      for Cell of Grid.Calculate_Layout (Items, Grid.Details, Inner_X, Rows_Y, List_W, Rows * Step, Columns, 0, Line)
      loop
         if Cell.Visible_Index in 1 .. Total then
            Entry_Row (Cell);
         end if;
      end loop;
      if Scrolls then
         Guikit.Widgets.Draw_Scrollbar
           (Rectangles => Front, Clip_Width => Width, Clip_Height => Height, Track_X => Inner_X + List_W,
            Track_Y => Rows_Y, Track_Length => Rows * Step,
            Thumb => Guikit.Layout.Calculate_Scrollbar_Thumb
              (Track_Length => Rows * Step, Visible_Amount => Rows, Total_Amount => Total,
               Scroll_Position => Natural'Min (First - 1, Total - Rows), Max_Scroll => Total - Rows,
               Min_Length => Guikit.Layout.Scrollbar_Min_Thumb (Line)),
            Line_Height => Line, Room => Bar_W);
      end if;
   end Entry_Rows;

   --  A dialog button: Open stands out as Files' default button does; each is lit while pointed at.
   procedure Button (Kind : Chooser_Part; X : Natural; Label : String; Default : Boolean) is
   begin
      Fill (X, Foot_Y, Button_W, 32,
            (if Under_Pointer (X, Foot_Y, Button_W, 32) then Hover_Color elsif Default then Selected_Item_Color
             else Input_Color));
      Border (X, Foot_Y, Button_W, 32, (if Default then Selection_Color else Border_Color));
      Words (X + 8, Foot_Y + 5, Button_W - 16, Label);
      Part (Kind, Role_Button, X, Foot_Y, Button_W, 32, Label);
   end Button;
   --  The name field: what is typed, which chooses the first entry it begins, or a path to open.
   procedure Name_Box is
      Typed : constant String := To_String (Folder.Nav.Typed);
      Caret : constant Natural := Inner_X + 8 + Guikit.Utf8.Display_Units (Typed) * 9;
   begin
      Fill (Inner_X, Foot_Y, Field_W, 32, Input_Color);
      Border (Inner_X, Foot_Y, Field_W, 32, Selection_Color);
      if Typed = "" then
         Words (Inner_X + 8, Foot_Y + 5, Field_W - 16, Text ("chooser_name"), Muted_Text_Color);
      else
         Words (Inner_X + 8, Foot_Y + 5, Field_W - 16, Typed);
      end if;
      if Caret < Inner_X + Field_W - 4 then
         Fill (Caret, Foot_Y + 7, 1, 18, Text_Color);
      end if;
      Part (Name_Field, Role_Text_Input, Inner_X, Foot_Y, Field_W, 32, Typed, Description => Text ("chooser_name"));
   end Name_Box;
begin
   Pane_Nodes.Clear;
   Chooser_Parts.Clear;
   Pane_X := B.X;
   Pane_Y := B.Y;
   Pane_Width := B.Width;
   Pane_Height := B.Height;
   Fill (0, 0, Width, Height, Modal_Backdrop_Color);
   Fill (B.X, B.Y, B.Width, B.Height, Pane_Color);
   Border (B.X, B.Y, B.Width, B.Height, Border_Color);
   Part (Panel_Part, Role_Dialog, B.X, B.Y, B.Width, B.Height, Text ("open_file"));
   Words (B.X + 16, B.Y + 10, B.Width - 32, Text ("open_file"));
   Navigation_Buttons;
   Path_Bar;
   Fill (Inner_X, Rows_Y, List_W, Rows * Step, Main_Color);
   Headings;
   if Browsing then
      null;
   elsif Folder.Failed then
      Words (Inner_X + 8, Rows_Y + 6, List_W - 16, Text ("io_failure"), Error_Text_Color);
   elsif Folder.Names.Is_Empty then
      Words (Inner_X + 8, Rows_Y + 6, List_W - 16, Text ("empty_list"), Muted_Text_Color);
   else
      Entry_Rows;
   end if;
   if Folder.Partial and then not Browsing then
      Words (Inner_X, Foot_Y - 26, List_W, Text ("partial"), Muted_Text_Color);
   end if;
   Name_Box;
   Button (Cancel_Part, Inner_X + Field_W + 8, Text ("cancel"), False);
   Button (Open_Part, Inner_X + Field_W + 16 + Button_W, Text ("open"), True);
end File_Chooser;
