package body Viewer_Print_Layout is
   use type Hostkit.Printing.Paper_Orientation;

   function Paper_Points (Paper : Hostkit.Printing.Paper_Size) return Size is
     (case Paper is
         when Hostkit.Printing.Printer_Paper | Hostkit.Printing.A4 => (595.28, 841.89),
         when Hostkit.Printing.Letter => (612.0, 792.0),
         when Hostkit.Printing.Legal => (612.0, 1008.0),
         when Hostkit.Printing.A3 => (841.89, 1190.55),
         when Hostkit.Printing.A5 => (419.53, 595.28));

   function Has_Area (Item : Size) return Boolean is
     (Item.Width'Valid and then Item.Height'Valid and then Item.Width > 0.0 and then Item.Height > 0.0);

   --  How much Page is scaled to fit a cell of Layout on Sheet.
   function Scale_In (Sheet : Size; Layout : Grid; Page : Size) return Long_Float is
     (if not Has_Area (Sheet) or else not Has_Area (Page) then 0.0
      else Long_Float'Min (Sheet.Width / Long_Float (Layout.Columns) / Page.Width,
                           Sheet.Height / Long_Float (Layout.Rows) / Page.Height));

   function Best_Grid (Count : Positive; Sheet, Page : Size) return Grid is
      Best : Grid := (1, Count);
   begin
      for Columns in 2 .. Count loop
         if Count mod Columns = 0 then
            declare
               Candidate : constant Grid := (Columns, Count / Columns);
            begin
               if Scale_In (Sheet, Candidate, Page) > Scale_In (Sheet, Best, Page) * 1.000_001 then
                  Best := Candidate;
               end if;
            end;
         end if;
      end loop;
      return Best;
   end Best_Grid;

   function Fit_Scale (Count : Positive; Sheet, Page : Size) return Long_Float is
     (Scale_In (Sheet, Best_Grid (Count, Sheet, Page), Page));

   function Turned (Paper : Size; Landscape : Boolean) return Size is
     (if Landscape then (Paper.Height, Paper.Width) else Paper);

   function Lies_Landscape
     (Orientation : Hostkit.Printing.Paper_Orientation; Count : Positive; Booklet : Boolean; Paper, Page : Size)
      return Boolean
   is
   begin
      if Booklet then
         return True;
      elsif Orientation /= Hostkit.Printing.Printer_Orientation then
         return Orientation = Hostkit.Printing.Landscape;
      end if;
      --  Landscape only when it is clearly better, so a square page stays upright.
      return Fit_Scale (Count, Turned (Paper, True), Page) > Fit_Scale (Count, Paper, Page) * 1.01;
   end Lies_Landscape;

   function Place (Sheet : Size; Layout : Grid; Slot : Positive; Page : Size; Actual : Boolean) return Box is
      Cell_Width : constant Long_Float := Sheet.Width / Long_Float (Layout.Columns);
      Cell_Height : constant Long_Float := Sheet.Height / Long_Float (Layout.Rows);
      Left : constant Long_Float := Cell_Width * Long_Float ((Slot - 1) mod Layout.Columns);
      Top : constant Long_Float := Cell_Height * Long_Float ((Slot - 1) / Layout.Columns);
      Scale : constant Long_Float :=
        (if Actual and then Layout.Columns * Layout.Rows = 1 and then Has_Area (Page) then 1.0
         else Scale_In (Sheet, Layout, Page));
      Width : constant Long_Float := (if Has_Area (Page) then Page.Width * Scale else 0.0);
      Height : constant Long_Float := (if Has_Area (Page) then Page.Height * Scale else 0.0);
   begin
      return (Left + (Cell_Width - Width) / 2.0, Top + (Cell_Height - Height) / 2.0, Width, Height);
   end Place;

   function Sides (Count : Natural; Per_Sheet : Positive; Booklet : Boolean) return Side_Vectors.Vector is
      Result : Side_Vectors.Vector;
   begin
      if Count = 0 then
         return Result;
      elsif not Booklet then
         for First in 0 .. (Count - 1) / Per_Sheet loop
            declare
               Item : Side := [others => 0];
            begin
               for Cell in 1 .. Per_Sheet loop
                  if First * Per_Sheet + Cell <= Count then
                     Item (Cell) := First * Per_Sheet + Cell;
                  end if;
               end loop;
               Result.Append (Item);
            end;
         end loop;
         return Result;
      end if;
      declare
         Padded : constant Positive := (Count + 3) / 4 * 4;
         function Real (Position : Positive) return Natural is (if Position <= Count then Position else 0);
      begin
         --  Sheet S has the outermost pages left: last and first in front, second and second last behind.
         for S in 0 .. Padded / 4 - 1 loop
            Result.Append (Side'(1 => Real (Padded - 2 * S), 2 => Real (1 + 2 * S), others => 0));
            Result.Append (Side'(1 => Real (2 + 2 * S), 2 => Real (Padded - 1 - 2 * S), others => 0));
         end loop;
      end;
      return Result;
   end Sides;
end Viewer_Print_Layout;
