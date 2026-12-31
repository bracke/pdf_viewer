with Ada.Containers.Generic_Array_Sort;
with Ada.Numerics.Long_Elementary_Functions;
with Pdflib.Display_Commands;
with Pdflib.Geometry;
with Pdflib.Rendering;

separate (Viewer_Document_Files)
procedure Add_Page
  (List : Pdflib.Display_Lists.Display_List; Data : Pdflib.Text.Extracted_Text;
   Pictures : Picture_Vectors.Vector; Item : in out Document)
is
   package T renames Pdflib.Text;
   package G renames Pdflib.Geometry;
   package DC renames Pdflib.Display_Commands;
   package DL renames Pdflib.Display_Lists;
   use type DC.Colour_Space_Kind;

   --  Points on the page as shown: y grows downward whatever the page's rotation.
   Shown : constant G.Matrix := Pdflib.Rendering.Page_Transform (List, 72.0);

   --  A rectangle on the page as shown.
   type Area is record
      Left, Top, Right, Bottom : Long_Float := 0.0;
   end record;

   type Point_Array is array (Positive range <>) of G.Point;

   function Area_Of (Points : Point_Array) return Area is
      Result : Area := (Long_Float'Last, Long_Float'Last, Long_Float'First, Long_Float'First);
   begin
      for P of Points loop
         declare
            Q : constant G.Point := G.Apply (Shown, P);
         begin
            Result := (Long_Float'Min (Result.Left, Q.X), Long_Float'Min (Result.Top, Q.Y),
                       Long_Float'Max (Result.Right, Q.X), Long_Float'Max (Result.Bottom, Q.Y));
         end;
      end loop;
      return Result;
   end Area_Of;

   function Area_Of (R : G.Rectangle) return Area is
     (Area_Of (Point_Array'[R.Lower_Left, (R.Upper_Right.X, R.Lower_Left.Y), (R.Lower_Left.X, R.Upper_Right.Y),
                             R.Upper_Right]));

   function Union (A, B : Area) return Area is
     ((Long_Float'Min (A.Left, B.Left), Long_Float'Min (A.Top, B.Top), Long_Float'Max (A.Right, B.Right),
       Long_Float'Max (A.Bottom, B.Bottom)));

   function Height (A : Area) return Long_Float is (A.Bottom - A.Top);
   function Middle (A : Area) return Long_Float is ((A.Top + A.Bottom) / 2.0);

   All_Text : constant Wide_Wide_String := T.Text (Data);
   Count    : constant Natural := T.Line_Count (Data);

   --  A part of a line: words no further apart than one and a half times the line's height.
   type Segment is record
      First, Last : Natural := 0;
      Place       : Area;
   end record;

   package Segment_Vectors is new Ada.Containers.Vectors (Positive, Segment);

   --  A line: its text without surrounding space, where it stands, its segments.
   type Line_Info is record
      First     : Positive := 1;
      Last      : Natural := 0;
      Place     : Area;
      Seg_First : Positive := 1;
      Seg_Last  : Natural := 0;
      Table     : Natural := 0;   --  the table holding its row, 0: none
   end record;

   type Line_Array is array (Positive range <>) of Line_Info;

   Lines    : Line_Array (1 .. Count);
   Segments : Segment_Vectors.Vector;

   package Index_Vectors is new Ada.Containers.Vectors (Positive, Positive);

   --  A row: lines side by side anywhere in the reading order, its cells their segments from left to right.
   type Row_Info is record
      Members : Index_Vectors.Vector;
      Cells   : Segment_Vectors.Vector;
   end record;

   package Row_Vectors is new Ada.Containers.Vectors (Positive, Row_Info);

   Rows : Row_Vectors.Vector;   --  down the page

   Body_Height : Long_Float := 0.0;

   procedure Read_Lines is
      Word_Index : Positive := 1;
   begin
      for I in 1 .. Count loop
         declare
            L : constant T.Text_Line := T.Line (Data, I);
            First : Positive := L.Text_First;
            Last : Natural := Natural'Min (L.Text_Last, All_Text'Last);
         begin
            while First <= Last and then Is_Space (All_Text (First)) loop
               First := First + 1;
            end loop;
            while Last >= First and then Is_Space (All_Text (Last)) loop
               Last := Last - 1;
            end loop;
            Lines (I) := (First => First, Last => Last, Place => Area_Of (L.Bounds), others => <>);
            Lines (I).Seg_First := Natural (Segments.Length) + 1;
            Lines (I).Seg_Last := Natural (Segments.Length);
            --  The line's words, grouped into segments.
            while Word_Index <= T.Word_Count (Data) and then T.Word (Data, Word_Index).Text_First <= L.Text_Last loop
               declare
                  W : constant T.Text_Word := T.Word (Data, Word_Index);
                  Place : constant Area := Area_Of (W.Bounds);
                  Limit : constant Long_Float := 1.5 * Long_Float'Max (1.0, Height (Lines (I).Place));
               begin
                  if W.Text_First >= L.Text_First then
                     if Lines (I).Seg_Last >= Lines (I).Seg_First
                       and then Long_Float'Max (Place.Left - Segments.Last_Element.Place.Right,
                                                Segments.Last_Element.Place.Left - Place.Right) <= Limit
                     then
                        declare
                           S : Segment := Segments.Last_Element;
                        begin
                           S.Last := W.Text_Last;
                           S.Place := Union (S.Place, Place);
                           Segments.Replace_Element (Segments.Last_Index, S);
                        end;
                     else
                        Segments.Append (Segment'(W.Text_First, W.Text_Last, Place));
                        Lines (I).Seg_Last := Natural (Segments.Length);
                     end if;
                  end if;
                  Word_Index := Word_Index + 1;
               end;
            end loop;
         end;
      end loop;
   end Read_Lines;

   function Is_Empty (I : Positive) return Boolean is (Lines (I).First > Lines (I).Last);

   procedure Measure is
      type Height_Array is array (Positive range <>) of Long_Float;
      procedure Sort is new Ada.Containers.Generic_Array_Sort (Positive, Long_Float, Height_Array);
      Heights : Height_Array (1 .. Count);
      Used : Natural := 0;
   begin
      for I in 1 .. Count loop
         if not Is_Empty (I) then
            Used := Used + 1;
            Heights (Used) := Height (Lines (I).Place);
         end if;
      end loop;
      if Used > 0 then
         Sort (Heights (1 .. Used));
         Body_Height := Heights ((Used + 1) / 2);
      end if;
   end Measure;

   --  Rows down the page: lines whose middles lie within half a line of the row's first.
   procedure Find_Rows is
      Order : Index_Vectors.Vector;
   begin
      for I in 1 .. Count loop
         if not Is_Empty (I) then
            declare
               At_Index : Positive := Natural (Order.Length) + 1;
            begin
               for K in 1 .. Natural (Order.Length) loop
                  if Middle (Lines (I).Place) < Middle (Lines (Order (K)).Place) then
                     At_Index := K;
                     exit;
                  end if;
               end loop;
               Order.Insert (At_Index, I);
            end;
         end if;
      end loop;
      for I of Order loop
         if Rows.Is_Empty
           or else abs (Middle (Lines (I).Place) - Middle (Lines (Rows.Last_Element.Members.First_Element).Place))
             >= 0.5 * Long_Float'Max (Height (Lines (I).Place),
                                      Height (Lines (Rows.Last_Element.Members.First_Element).Place))
         then
            Rows.Append (Row_Info'(others => <>));
         end if;
         declare
            Row : Row_Info := Rows.Last_Element;
         begin
            Row.Members.Append (I);
            for S in Lines (I).Seg_First .. Lines (I).Seg_Last loop
               declare
                  Cell : constant Segment := Segments (S);
                  At_Index : Positive := Natural (Row.Cells.Length) + 1;
               begin
                  for C in 1 .. Natural (Row.Cells.Length) loop
                     if Cell.Place.Left < Row.Cells (C).Place.Left then
                        At_Index := C;
                        exit;
                     end if;
                  end loop;
                  Row.Cells.Insert (At_Index, Cell);
               end;
            end loop;
            Rows.Replace_Element (Rows.Last_Index, Row);
         end;
      end loop;
   end Find_Rows;

   Most_Columns : constant := 20;

   --  Whether row B's cells line up with row A's, one by one.
   function Lined_Up (A, B : Row_Info) return Boolean is
     (Natural (A.Cells.Length) = Natural (B.Cells.Length)
      and then (for all C in 1 .. Natural (A.Cells.Length) =>
                  B.Cells (C).Place.Left <= A.Cells (C).Place.Right
                  and then B.Cells (C).Place.Right >= A.Cells (C).Place.Left));

   --  A table: its first row and how many.
   type Table_Info is record
      First_Row, Row_Count : Positive := 1;
      Done                 : Boolean := False;
   end record;

   package Table_Vectors is new Ada.Containers.Vectors (Positive, Table_Info);

   Tables : Table_Vectors.Vector;

   procedure Find_Tables is
      R : Positive := 1;
   begin
      while R <= Natural (Rows.Length) loop
         declare
            Cells : constant Natural := Natural (Rows (R).Cells.Length);
            S : Positive := R + 1;
         begin
            if Cells in 2 .. Most_Columns then
               while S <= Natural (Rows.Length) and then Lined_Up (Rows (R), Rows (S)) loop
                  S := S + 1;
               end loop;
            end if;
            if S - R >= 2 and then Cells in 2 .. Most_Columns then
               Tables.Append (Table_Info'(First_Row => R, Row_Count => S - R, Done => False));
               for K in R .. S - 1 loop
                  for L of Rows (K).Members loop
                     Lines (L).Table := Natural (Tables.Length);
                  end loop;
               end loop;
               R := S;
            else
               R := R + 1;
            end if;
         end;
      end loop;
   end Find_Tables;

   Page_Area : constant Area := Area_Of (G.Rectangle'((0.0, 0.0), (List.Page_Width, List.Page_Height)));
   Half : constant Long_Float := (Page_Area.Left + Page_Area.Right) / 2.0;

   --  Two columns: at least three wide parts of lines wholly on each side of the page's middle, few across it.
   --  Wide: on average at least 0.45 of half the page, which a column's text is and a table's cells are not.
   function Column_Count return Positive is
      Wide : constant Long_Float := 0.45 * (Half - Page_Area.Left);
      Left, Right, Across : Natural := 0;
      Left_Width, Right_Width : Long_Float := 0.0;
   begin
      for S of Segments loop
         if S.Place.Right <= Half then
            Left := Left + 1;
            Left_Width := Left_Width + (S.Place.Right - S.Place.Left);
         elsif S.Place.Left >= Half then
            Right := Right + 1;
            Right_Width := Right_Width + (S.Place.Right - S.Place.Left);
         else
            Across := Across + 1;
         end if;
      end loop;
      return (if Left >= 3 and then Right >= 3 and then 4 * Across <= Left + Right
                and then Left_Width >= Wide * Long_Float (Left) and then Right_Width >= Wide * Long_Float (Right)
              then 2 else 1);
   end Column_Count;

   --  Styles.

   type Font_Styles is array (Positive range <>) of Run_Style;

   function Font_Style (Font : Positive) return Run_Style is
      Name : constant String := DL.Font_Name (List, Font);
      Flags : constant DL.Font_Style := DL.Style (List, Font);
      Last : Natural := Name'Last;
      Result : Run_Style;
   begin
      --  The family: the name before a style suffix, without PostScript's PS and MT endings.
      for I in Name'Range loop
         if Name (I) in '-' | ',' then
            Last := I - 1;
            exit;
         end if;
      end loop;
      for Suffix in 1 .. 3 loop
         declare
            Ending : constant String := (case Suffix is when 1 => "PSMT", when 2 => "MT", when others => "PS");
         begin
            if Last - Name'First + 1 > Ending'Length and then Name (Last - Ending'Length + 1 .. Last) = Ending then
               Last := Last - Ending'Length;
            end if;
         end;
      end loop;
      Last := Natural'Min (Last, Name'First + Family_Length - 1);
      for I in Name'First .. Last loop
         if Name (I) in 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | ' ' then
            Result.Family_Last := Result.Family_Last + 1;
            Result.Family (Result.Family_Last) := Name (I);
         end if;
      end loop;
      Result.Kind := (if Flags.Fixed_Pitch then Mono elsif Flags.Serif then Serif else Sans);
      Result.Bold := Flags.Bold;
      Result.Italic := Flags.Italic;
      return Result;
   end Font_Style;

   function Make_Fonts return Font_Styles is
      Result : Font_Styles (1 .. DL.Font_Count (List));
   begin
      for F in Result'Range loop
         Result (F) := Font_Style (F);
      end loop;
      return Result;
   end Make_Fonts;

   Fonts : constant Font_Styles := Make_Fonts;

   function Component (V : Long_Float) return Natural is
     (Natural (Long_Float'Rounding (255.0 * Long_Float'Max (0.0, Long_Float'Min (1.0, V)))));

   Last_Style : Run_Style;
   Known_Scale : Long_Float := 0.0;   --  of the text and page matrices of the last run placed

   --  The style of the character at Index: its glyph's font, size and fill colour.
   function Style_At (Index : Positive) return Run_Style is
      Glyph : constant Natural := T.Cluster_Of (Data, Index);
   begin
      if Glyph = 0 then
         return Last_Style;
      end if;
      declare
         C : constant T.Text_Cluster := T.Cluster (Data, Glyph);
         Result : Run_Style := (if C.Font in Fonts'Range then Fonts (C.Font) else (others => <>));
      begin
         --  The box spans the font's ascent and descent; the run says its size.
         Result.Size := Height (Area_Of (Point_Array (C.Box)));
         if C.Run in 1 .. List.Length then
            declare
               Run : constant DC.Command := List.Element (C.Run);
               Fill : constant DC.Colour := Run.Fill_Colour;
               V : DC.Component_Array renames Fill.Components;
               function Scale (M : G.Matrix) return Long_Float is
                 (Ada.Numerics.Long_Elementary_Functions.Sqrt (abs (M.A * M.D - M.B * M.C)));
            begin
               --  A run that continues another has the scale of the last one placed.
               if Run.Text.Matrix_Known then
                  Known_Scale := Scale (Run.Text.Text_Matrix) * Scale (Run.Transform);
               end if;
               if Known_Scale > 0.0 and then Run.Text.Size * Known_Scale > 0.0 then
                  Result.Size := Run.Text.Size * Known_Scale;
               end if;
               case Fill.Space is
                  when DC.Device_Gray =>
                     Result.Red := Component (V (1));
                     Result.Green := Result.Red;
                     Result.Blue := Result.Red;
                  when DC.Device_RGB =>
                     Result.Red := Component (V (1));
                     Result.Green := Component (V (2));
                     Result.Blue := Component (V (3));
                  when DC.Device_CMYK =>
                     Result.Red := Component ((1.0 - V (1)) * (1.0 - V (4)));
                     Result.Green := Component ((1.0 - V (2)) * (1.0 - V (4)));
                     Result.Blue := Component ((1.0 - V (3)) * (1.0 - V (4)));
               end case;
            end;
         end if;
         Result.Size := Long_Float'Max (1.0, Long_Float'Rounding (2.0 * Result.Size) / 2.0);
         Last_Style := Result;
         return Result;
      end;
   end Style_At;

   --  Text being gathered into a block, in runs of one style.
   type Piece is record
      Style : Run_Style;
      Text  : Unbounded_Wide_Wide_String;
   end record;

   package Piece_Vectors is new Ada.Containers.Vectors (Positive, Piece);

   Pending : Piece_Vectors.Vector;

   procedure Add (Style : Run_Style; C : Wide_Wide_Character) is
   begin
      if not Pending.Is_Empty and then Pending.Last_Element.Style = Style then
         declare
            P : Piece := Pending.Last_Element;
         begin
            Append (P.Text, C);
            Pending.Replace_Element (Pending.Last_Index, P);
         end;
      else
         Pending.Append (Piece'(Style, To_Unbounded_Wide_Wide_String ([1 => C])));
      end if;
   end Add;

   procedure Add_Text (First : Positive; Last : Natural) is
   begin
      for I in First .. Last loop
         Add ((if Is_Space (All_Text (I)) then Last_Style else Style_At (I)), All_Text (I));
      end loop;
   end Add_Text;

   --  Joins the next line to the text gathered: a hyphen at its end removed, else a space between.
   procedure Join is
      P : Piece := Pending.Last_Element;
      N : constant Natural := Length (P.Text);
   begin
      if N > 1 and then Element (P.Text, N) = '-' and then Element (P.Text, N - 1) not in ' ' | '-' then
         Delete (P.Text, N, N);
         Pending.Replace_Element (Pending.Last_Index, P);
      else
         Add (P.Style, ' ');
      end if;
   end Join;

   --  The block for the gathered text, its runs stored.
   procedure Store (Kind : Block_Kind; Row, Column : Natural := 0) is
      First : constant Positive := Natural (Item.Runs.Length) + 1;
   begin
      for P of Pending loop
         declare
            Text : constant Wide_Wide_String := To_Wide_Wide_String (P.Text);
         begin
            if Text'Length > 0 then
               Item.Runs.Append (Text_Run'(Length => Text'Length, Style => P.Style, Text => Text));
            end if;
         end;
      end loop;
      Item.Blocks.Append (Block'(Kind => Kind, First_Run => First, Last_Run => Natural (Item.Runs.Length),
                                 Row => Row, Column => Column, others => <>));
      Pending.Clear;
   end Store;

   Kind     : Block_Kind := Paragraph;
   Previous : Natural := 0;   --  1 once a part is in the paragraph being gathered (at Previous_Place)

   procedure Finish is
   begin
      if not Pending.Is_Empty then
         Store (Kind);
      end if;
      Previous := 0;
   end Finish;

   function Kind_Of (H : Long_Float) return Block_Kind is
     (if Body_Height <= 0.0 then Paragraph elsif H >= 1.6 * Body_Height then Title
      elsif H >= 1.25 * Body_Height then Heading else Paragraph);

   Previous_Place : Area;

   --  Puts a part of a line, a paragraph's next line or the first of a new block.
   procedure Put_Part (Part : Segment) is
      H : constant Long_Float := Height (Part.Place);
      This_Kind : constant Block_Kind := Kind_Of (H);
   begin
      if Previous = 0
        or else abs (H - Height (Previous_Place)) > 0.15 * Long_Float'Max (H, 1.0)
        or else This_Kind /= Kind
        or else abs (Middle (Part.Place) - Middle (Previous_Place)) - (H + Height (Previous_Place)) / 2.0
                > 0.8 * Long_Float'Max (H, 1.0)
      then
         Finish;
         Kind := This_Kind;
      else
         Join;
      end if;
      Add_Text (Part.First, Part.Last);
      Previous := 1;
      Previous_Place := Part.Place;
   end Put_Part;

   procedure Put_Table (First_Row : Positive; Row_Count : Positive) is
      Columns : constant Positive := Natural (Rows (First_Row).Cells.Length);
   begin
      Finish;
      Item.Blocks.Append (Block'(Kind => Table_Start, Rows => Row_Count, Columns => Columns, others => <>));
      for R in 1 .. Row_Count loop
         for C in 1 .. Columns loop
            declare
               Cell : constant Segment := Rows (First_Row + R - 1).Cells (C);
            begin
               Add_Text (Cell.First, Cell.Last);
               Store (Table_Cell, R, C);
            end;
         end loop;
      end loop;
      Item.Blocks.Append (Block'(Kind => Table_End, others => <>));
   end Put_Table;

   --  The pictures in order down the page, and the next to place.
   type Index_Array is array (Positive range <>) of Positive;
   Order : Index_Array (1 .. Natural (Pictures.Length));
   Next_Picture : Positive := 1;

   procedure Sort_Pictures is
   begin
      for I in Order'Range loop
         Order (I) := I;
      end loop;
      for I in Order'Range loop
         for J in I + 1 .. Order'Last loop
            if Pictures (Order (J)).Top < Pictures (Order (I)).Top then
               declare
                  Swap : constant Positive := Order (I);
               begin
                  Order (I) := Order (J);
                  Order (J) := Swap;
               end;
            end if;
         end loop;
      end loop;
   end Sort_Pictures;

   --  Places the pictures whose top is above Top (all of them for Long_Float'Last).
   procedure Put_Pictures (Top : Long_Float) is
   begin
      while Next_Picture <= Order'Last and then Pictures (Order (Next_Picture)).Top <= Top loop
         Finish;
         Item.Pictures.Append (Pictures (Order (Next_Picture)));
         Item.Blocks.Append (Block'(Kind => Picture, Image => Natural (Item.Pictures.Length), others => <>));
         Next_Picture := Next_Picture + 1;
      end loop;
   end Put_Pictures;

begin
   if not Item.Columns.Is_Empty then
      Item.Blocks.Append (Block'(Kind => Page_Break, others => <>));
   end if;
   Read_Lines;
   Measure;
   Find_Rows;
   Item.Columns.Append (Column_Count);
   --  Lines of two columns side by side are no table.
   if Item.Columns.Last_Element = 1 then
      Find_Tables;
   end if;
   Sort_Pictures;
   --  The text in pdflib's reading order; a table where its first line comes.
   for I in 1 .. Count loop
      if not Is_Empty (I) then
         Put_Pictures (Lines (I).Place.Top);
         if Lines (I).Table = 0 then
            for S in Lines (I).Seg_First .. Lines (I).Seg_Last loop
               Put_Part (Segments (S));
            end loop;
         elsif not Tables (Lines (I).Table).Done then
            Put_Table (Tables (Lines (I).Table).First_Row, Tables (Lines (I).Table).Row_Count);
            Tables.Reference (Lines (I).Table).Done := True;
         end if;
      end if;
   end loop;
   Finish;
   Put_Pictures (Long_Float'Last);
end Add_Page;
