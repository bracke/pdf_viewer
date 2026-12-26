with Ada.Containers;
with Ada.Numerics.Long_Elementary_Functions;
with Pdflib.Diagnostics;
with Pdflib.Pages;
with Viewer_Page_Files;

package body Viewer_Print_Sheets is
   use type Pdflib.Status;

   function Page_Size (Doc : Pdflib.Documents.Document; Page : Positive) return Viewer_Print_Layout.Size is
      Descriptor : Pdflib.Pages.Page_Descriptor;
      Log : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status := Pdflib.Invalid_Argument;
   begin
      if Page <= Pdflib.Pages.Count (Doc) then
         Pdflib.Pages.Get (Doc, Page, Descriptor, Log, Result);
      end if;
      return (if Result = Pdflib.Success then (Descriptor.Width, Descriptor.Height) else (0.0, 0.0));
   end Page_Size;

   function Dots_For (Sheet : Viewer_Print_Layout.Size; Wanted : Long_Float) return Long_Float is
      Area : constant Long_Float := Sheet.Width * Sheet.Height / 72.0 / 72.0;
   begin
      if not (Sheet.Width > 0.0 and then Sheet.Height > 0.0) or else not (Wanted > 0.0) or else Area > 1.0E9 then
         return 0.0;
      elsif Area * Wanted * Wanted <= Long_Float (Most_Pixels) then
         return Wanted;
      end if;
      return Long_Float'Floor (Ada.Numerics.Long_Elementary_Functions.Sqrt (Long_Float (Most_Pixels) / Area));
   end Dots_For;

   --  Points as pixels at Dots.
   function Pixels (Points, Dots : Long_Float) return Integer is (Integer (Long_Float'Rounding (Points * Dots / 72.0)));

   --  Draws Page into Picture with its top left corner at X, Y, cut at Picture's edges.
   procedure Blit (Picture : in out Imagelib.Image; Page : Imagelib.Image; X, Y : Integer) is
   begin
      for Row in 0 .. Page.Height - 1 loop
         declare
            Target_Row : constant Integer := Y + Row;
            First : constant Integer := Integer'Max (0, -X);
            Last : constant Integer := Integer'Min (Page.Width - 1, Picture.Width - 1 - X);
         begin
            if Target_Row in 0 .. Picture.Height - 1 and then First <= Last then
               for Column in First .. Last loop
                  for Channel in 0 .. 3 loop
                     Picture.Pixels.Replace_Element
                       ((Target_Row * Picture.Width + X + Column) * 4 + Channel,
                        Page.Pixels ((Row * Page.Width + Column) * 4 + Channel));
                  end loop;
               end loop;
            end if;
         end;
      end loop;
   end Blit;

   procedure Compose
     (Doc : Pdflib.Documents.Document; Pages : Pdflib.Page_Copies.Choice_Vectors.Vector;
      Item : Viewer_Print_Layout.Side; Layout : Viewer_Print_Layout.Grid; Sheet : Viewer_Print_Layout.Size;
      Dots : Long_Float; Actual : Boolean; Picture : out Imagelib.Image; Ok : out Boolean)
   is
      Width : constant Integer := Pixels (Sheet.Width, Dots);
      Height : constant Integer := Pixels (Sheet.Height, Dots);
   begin
      Picture := (others => <>);
      Ok := False;
      if Width < 1 or else Height < 1 or else Long_Long_Integer (Width) * Long_Long_Integer (Height) > Most_Pixels then
         return;
      end if;
      Picture.Width := Width;
      Picture.Height := Height;
      Picture.Pixels := Imagelib.Byte_Vectors.To_Vector (255, Ada.Containers.Count_Type (Width * Height * 4));
      for Cell in 1 .. Layout.Columns * Layout.Rows loop
         if Item (Cell) in 1 .. Pages.Last_Index then
            declare
               Number : constant Positive := Pages (Item (Cell)).Page;
               Size : constant Viewer_Print_Layout.Size := Page_Size (Doc, Number);
               Place : constant Viewer_Print_Layout.Box :=
                 Viewer_Print_Layout.Place (Sheet, Layout, Cell, Size, Actual);
               Page : Imagelib.Image;
               Drawn : Boolean;
            begin
               if Size.Width <= 0.0 or else Place.Width <= 0.0 then
                  return;
               end if;
               Viewer_Page_Files.Render (Doc, Number, Page, Drawn, Place.Width / Size.Width * Dots);
               if not Drawn then
                  return;
               end if;
               Blit (Picture, Page, Pixels (Place.X, Dots), Pixels (Place.Y, Dots));
            end;
         end if;
      end loop;
      Ok := True;
   end Compose;
end Viewer_Print_Sheets;
