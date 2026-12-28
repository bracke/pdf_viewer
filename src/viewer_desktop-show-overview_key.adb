separate (Viewer_Desktop.Show)
procedure Overview_Key (E : Event) is
   Key : constant K.Key := E.Key;
   Page_X : constant Integer := Integer (Long_Float (E.X) * Scale);
   X : constant Integer := (if RTL then Width - Page_X - 1 else Page_X);
   Y : constant Integer := Integer (Long_Float (E.Y) * Scale);
   T : View renames Tabs (Current);
   Count : constant Natural := (if T.Id = 0 then 0 else Inspect (App, T.Id).Pages);
   Columns : constant Positive := Grid_Columns;
   Rows : constant Positive := Grid_Rows;
   Top_Y : constant := 120;

   procedure Leave is
   begin
      Dialog := Reading_Page;
      Win.Dirty := True;
   end Leave;

   --  The chosen position moves By places, and the grid scrolls to keep it shown.
   procedure Move (By : Integer) is
      Row : Natural;
   begin
      T.Grid_Pick := Integer'Max (1, Integer'Min (Count, T.Grid_Pick + By));
      Row := (T.Grid_Pick - 1) / Columns;
      if Row < T.Grid_Top then
         T.Grid_Top := Row;
      elsif Row >= T.Grid_Top + Rows then
         T.Grid_Top := Row - Rows + 1;
      end if;
      Win.Dirty := True;
   end Move;

   --  The page at position Place is shown, and the overview closes.
   procedure Open (Place : Positive) is
   begin
      Leave;
      Jump (Shown (T, Place, Count));
   end Open;

   procedure Click is
      Column : constant Integer := (X - Grid_Left) / Grid_Cell;
      Row : constant Integer := (Y - Top_Y) / (Grid_Cell + 6);
   begin
      if X >= Grid_Left and then Y >= Top_Y and then Column < Columns and then Row < Rows
        and then (T.Grid_Top + Row) * Columns + Column + 1 <= Count
      then
         Open ((T.Grid_Top + Row) * Columns + Column + 1);
      end if;
   end Click;

   --  Arrows go the way they point on the screen, so a frame mirrored right to left swaps Left and Right.
   function Across return Integer is (if RTL then -1 else 1);

   procedure Key_Input is
   begin
      case Key is
         when K.Escape => Leave;
         when K.E =>
            if E.Primary then
               Leave;
            end if;
         when K.Left => Move (-Across);
         when K.Right => Move (Across);
         when K.Up => Move (-Columns);
         when K.Down => Move (Columns);
         when K.Page_Up => Move (-(Columns * Rows));
         when K.Page_Down => Move (Columns * Rows);
         when K.Home => Move (-Count);
         when K.Key_End => Move (Count);
         when K.Enter | K.Space => Open (T.Grid_Pick);
         when others => null;
      end case;
   end Key_Input;
begin
   if Count = 0 then
      Leave;
   elsif E.Click then
      Click;
   elsif E.DY /= 0 and then not Win.Pressed then
      T.Grid_Top := Integer'Max (0, Integer'Min ((Count - 1) / Columns, T.Grid_Top + (if E.DY > 0 then -1 else 1)));
      Win.Dirty := True;
   else
      Key_Input;
   end if;
end Overview_Key;
