with Hostkit.Printing;
with Viewer_Print_Layout;
separate (Viewer_Desktop.Show.Frame.Draw.Draw_Dialog)
--  The print dialog's preview: one side of a sheet as the job prints it, laid out by
--  Viewer_Print_Layout as the printed sheets are, with the pages' thumbnails in their boxes, or
--  a plain box with the page's number while a thumbnail is not ready. Page Up and Page Down
--  choose the side.
procedure Print_Preview (Room : Box) is
   package Layout renames Viewer_Print_Layout;
   Left : constant Natural := Room.X;
   Room_Width : constant Integer := Room.Width;
   Room_Height : constant Integer := Room.Height;
   Job : Viewer_Printing.Options := Print_Choice;
   Pages : Pdflib.Page_Copies.Choice_Vectors.Vector;
   --  The page each thumbnail slot was asked for on this side, so two pages never take turns in one.
   Asked : array (Thumbs'Range) of Natural := [others => 0];

   --  A line under or in place of the preview, which a screen reader hears too.
   procedure Line (At_Y : Natural; Value : String) is
   begin
      Label (Left, At_Y, Room_Width, Value);
      Pane_Nodes.Append (Accessibility_Node'(Role => Role_Static_Text, X => Left, Y => At_Y, Width => Room_Width,
                                             Height => 22, Name => To_Unbounded_String (Value), others => <>));
   end Line;
   --  The cached thumbnail of Page, or 0.
   function Thumb_Of (Page : Positive) return Natural is
   begin
      for I in Thumbs'Range loop
         if Thumbs (I).Version.Id = Tab.Id and then Thumbs (I).Version.Document = Info.Version.Document
           and then Thumbs (I).Page = Page and then Thumbs (I).Width > 0
         then
            return I;
         end if;
      end loop;
      return 0;
   end Thumb_Of;

   --  A page's shape from its thumbnail; A4 until that is ready.
   function Size_Of (Page : Positive) return Layout.Size is
      T : constant Natural := Thumb_Of (Page);
   begin
      return (if T = 0 then Layout.Paper_Points (Hostkit.Printing.A4)
              else (Long_Float (Thumbs (T).Width), Long_Float (Thumbs (T).Height)));
   end Size_Of;
begin
   if Room_Width < 120 or else Room_Height < 120 or else Info.Pages = 0 then
      return;
   end if;
   Job.Pages := To_Unbounded_String (UTF.Encode (Wide.To_Wide_Wide_String (Field)));
   if not Viewer_Printing.Chosen (Job, Info.Pages, Pages) then
      Line (Room.Y, Text ("print_no_preview"));
      return;
   end if;
   declare
      Count : constant Positive := Viewer_Printing.Sheet_Count (Job);
      First : constant Layout.Size := Size_Of (Pages.First_Element.Page);
      Paper : constant Layout.Size := Layout.Paper_Points (Job.Paper);
      Sheet : constant Layout.Size :=
        Layout.Turned (Paper, Layout.Lies_Landscape (Job.Orientation, Count, Job.Booklet, Paper, First));
      Grid : constant Layout.Grid := Layout.Best_Grid (Count, Sheet, First);
      Sides : constant Layout.Side_Vectors.Vector := Layout.Sides (Natural (Pages.Length), Count, Job.Booklet);
      Scale : constant Long_Float :=
        Long_Float'Min (Long_Float (Room_Width) / Sheet.Width, Long_Float (Room_Height) / Sheet.Height);
      Sheet_Width : constant Natural := Natural (Sheet.Width * Scale);
      Sheet_Height : constant Natural := Natural (Sheet.Height * Scale);
      Left_Edge : constant Natural := Left + (Room_Width - Sheet_Width) / 2;
      Top_Edge : constant Natural := Room.Y;
      Number : constant Positive := Integer'Min (Print_Sheet, Natural (Sides.Length));
      Clip : constant Guikit.Draw.Image_Rectangle := (Left_Edge, Top_Edge, Sheet_Width, Sheet_Height);
   begin
      --  Page Down past the last side stays on it.
      Print_Sheet := Number;
      Rect (Left_Edge - 1, Top_Edge - 1, Sheet_Width + 2, Sheet_Height + 2, Border_Color);
      Rect (Left_Edge, Top_Edge, Sheet_Width, Sheet_Height, Input_Color);
      for Cell in 1 .. Grid.Columns * Grid.Rows loop
         if Sides (Number) (Cell) > 0 then
            declare
               Page : constant Positive := Pages (Sides (Number) (Cell)).Page;
               B : constant Layout.Box := Layout.Place (Sheet, Grid, Cell, Size_Of (Page), Job.Actual_Size);
               Box_Left : constant Integer := Left_Edge + Integer (B.X * Scale);
               Box_Top : constant Integer := Top_Edge + Integer (B.Y * Scale);
               Box_Width : constant Natural := Natural'Max (1, Natural (B.Width * Scale));
               Box_Height : constant Natural := Natural'Max (1, Natural (B.Height * Scale));
               T : constant Natural := Thumb_Of (Page);
               Slot : constant Positive := Thumb_Slot (Info.Version, Page);
            begin
               if T > 0 then
                  Images.Append (Guikit.Draw.Image_Quad'
                                   (Thumbs (T).Bytes, Thumbs (T).Width, Thumbs (T).Height,
                                    (Box_Left, Box_Top, Box_Width, Box_Height), Clip));
               else
                  Rect (Natural'Max (Box_Left, Left_Edge), Natural'Max (Box_Top, Top_Edge),
                        Natural'Min (Box_Width, Sheet_Width), Natural'Min (Box_Height, Sheet_Height),
                        Alternate_Row_Color);
                  Label (Natural'Max (Box_Left, Left_Edge) + 4, Natural'Max (Box_Top, Top_Edge) + 4,
                         Natural'Min (Box_Width, Sheet_Width), Page'Image);
                  if Asked (Slot) in 0 | Page and then not Tab.Failed then
                     Asked (Slot) := Page;
                     Preview (App, Tab.Id, Page, 96, Status, Background => True);
                  end if;
               end if;
            end;
         end if;
      end loop;
      Line (Top_Edge + Sheet_Height + 10, Text ("print_sheet") & Number'Image & " /" & Natural (Sides.Length)'Image);
   end;
end Print_Preview;
