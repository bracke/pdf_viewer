with Ada.Environment_Variables;
with Ada.Text_IO;
with Hostkit;
with Hostkit.Host;
with Hostkit.Printing;
with Imagelib;
with Pdflib.Pages;
with Pdflib.Testing.Writer;
with Viewer_Print_Layout;
with Viewer_Print_Sheets;
with Viewer_Printing;
separate (State_Checks)
--  Sheet layouts: the paper, the grid and orientation chosen, each page's box, the order of
--  booklet pages, sheets put together as pictures, and the paper, orientation, scaling and pages a
--  sheet handed to lp, through the fake spooler as in Check_Printing.
procedure Check_Print_Layout is
   package L renames Viewer_Print_Layout;
   package P renames Viewer_Printing;
   package HP renames Hostkit.Printing;
   use type L.Grid;
   use type L.Side;
   Spooler : constant String := D.Full_Name (Root & "tests/bin/fake_spooler");
   Spool : constant String := Temp & "/layout-spool";
   Log : constant String := Spool & "/log.txt";
   Black : constant String := Temp & "/print-black.pdf";
   A4 : constant L.Size := L.Paper_Points (HP.A4);
   Wide : constant L.Size := (200.0, 100.0);

   function Near (A, B : Long_Float) return Boolean is (abs (A - B) < 0.01);

   function Logged return Hostkit.String_Vectors.Vector is
      File : Ada.Text_IO.File_Type;
      Result : Hostkit.String_Vectors.Vector;
   begin
      Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Log);
      while not Ada.Text_IO.End_Of_File (File) loop
         Result.Append (To_Unbounded_String (Ada.Text_IO.Get_Line (File)));
      end loop;
      Ada.Text_IO.Close (File);
      return Result;
   end Logged;

   function Has (Lines : Hostkit.String_Vectors.Vector; Text : String) return Boolean is
     (Lines.Contains (To_Unbounded_String (Text)));

   --  Three 200 x 100 pages painted black.
   function Document return String is
      W : Pdflib.Testing.Writer.Writer;
      Ink : constant String := "0 0 0 rg 0 0 200 100 re f";
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R 4 0 R 5 0 R] /Count 3 >>");
      for Page in 3 .. 5 loop
         W.Object (Page, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 100] /Contents 6 0 R >>");
      end loop;
      W.Stream (6, "", Ink);
      W.Classic_Xref ("<< /Size 7 /Root 1 0 R >>");
      return [for B of W.Bytes => Character'Val (B)];
   end Document;

   procedure Reset_Spool is
   begin
      if D.Exists (Spool) then
         D.Delete_Tree (Spool);
      end if;
      D.Create_Directory (Spool);
   end Reset_Spool;

   --  The paper, grids and orientation.
   procedure Check_Shapes is
   begin
      Assert (Near (A4.Width, 595.28) and then Near (A4.Height, 841.89)
              and then Near (L.Paper_Points (HP.Printer_Paper).Width, 595.28)
              and then Near (L.Paper_Points (HP.Letter).Height, 792.0), "paper sizes");
      Assert (L.Best_Grid (4, A4, A4) = (2, 2) and then L.Best_Grid (2, L.Turned (A4, True), A4) = (2, 1)
              and then L.Best_Grid (6, A4, A4) = (2, 3), "grids");
      Assert (L.Lies_Landscape (HP.Printer_Orientation, 2, False, A4, A4)
              and then not L.Lies_Landscape (HP.Printer_Orientation, 4, False, A4, A4)
              and then L.Lies_Landscape (HP.Printer_Orientation, 1, False, A4, Wide)
              and then not L.Lies_Landscape (HP.Portrait, 2, False, A4, A4)
              and then L.Lies_Landscape (HP.Portrait, 2, True, A4, A4), "orientation");
   end Check_Shapes;

   --  Boxes and side order.
   procedure Check_Pure is
      Booklet : constant L.Side_Vectors.Vector := L.Sides (5, 2, True);
      Plain : constant L.Side_Vectors.Vector := L.Sides (5, 4, False);
      Alone : constant L.Box := L.Place ((400.0, 300.0), (1, 1), 1, Wide, Actual => True);
      Fitted : constant L.Box := L.Place ((400.0, 300.0), (1, 1), 1, Wide, Actual => False);
      Right : constant L.Box := L.Place ((400.0, 300.0), (2, 1), 2, Wide, Actual => True);
   begin
      Check_Shapes;
      Assert (Near (Alone.Width, 200.0) and then Near (Alone.X, 100.0) and then Near (Alone.Y, 100.0),
              "a page at its own size, centred");
      Assert (Near (Fitted.Width, 400.0) and then Near (Fitted.Height, 200.0) and then Near (Fitted.Y, 50.0),
              "a page fitted to its sheet");
      Assert (Near (Right.X, 200.0) and then Near (Right.Width, 200.0), "own size only alone on a sheet");
      Assert (Natural (Booklet.Length) = 4
              and then Booklet (1) = L.Side'(1 => 0, 2 => 1, others => 0)
              and then Booklet (2) = L.Side'(1 => 2, 2 => 0, others => 0)
              and then Booklet (3) = L.Side'(1 => 0, 2 => 3, others => 0)
              and then Booklet (4) = L.Side'(1 => 4, 2 => 5, others => 0), "booklet order padded to eight");
      Assert (Natural (Plain.Length) = 2 and then Plain (2) = L.Side'(1 => 5, others => 0)
              and then L.Sides (0, 1, False).Is_Empty, "sides of four pages");
   end Check_Pure;

   --  Two pages side by side on a sheet, and one with an empty cell.
   procedure Check_Compose is
      Doc : Pdflib.Documents.Document;
      Pages : Pdflib.Page_Copies.Choice_Vectors.Vector;
      Picture : Imagelib.Image;
      Ok : Boolean;
      function Dark (X, Y : Natural) return Boolean is
        (Natural (Imagelib.Byte'(Picture.Pixels ((Y * Picture.Width + X) * 4))) < 64);
   begin
      Pdflib.Documents.Open_File (Doc, Black, Pdflib.Limits.Default_Profile, Code, Repair => False);
      Assert (Code = Pdflib.Success and then Pdflib.Pages.Count (Doc) = 3, "the black document opens");
      Assert (Near (Viewer_Print_Sheets.Page_Size (Doc, 1).Width, 200.0), "a page's size");
      Assert (Near (Viewer_Print_Sheets.Dots_For ((400.0, 300.0), 72.0), 72.0)
              and then Viewer_Print_Sheets.Dots_For ((1.0E5, 1.0E5), 300.0) < 300.0
              and then Viewer_Print_Sheets.Dots_For ((0.0, 1.0), 300.0) = 0.0, "sheet resolutions");
      Pages.Append (Pdflib.Page_Copies.Page_Choice'(Page => 1, others => <>));
      Pages.Append (Pdflib.Page_Copies.Page_Choice'(Page => 2, others => <>));
      Viewer_Print_Sheets.Compose (Doc, Pages, [1 => 1, 2 => 2, others => 0], (2, 1), (400.0, 300.0), 72.0, False,
                                   Picture, Ok);
      Assert (Ok and then Picture.Width = 400 and then Picture.Height = 300, "a sheet put together");
      Assert (Dark (100, 150) and then Dark (300, 150) and then not Dark (100, 20) and then not Dark (300, 280),
              "both pages in their cells, the margins white");
      Viewer_Print_Sheets.Compose (Doc, Pages, [1 => 1, others => 0], (2, 1), (400.0, 300.0), 72.0, False,
                                   Picture, Ok);
      Assert (Ok and then Dark (100, 150) and then not Dark (300, 150), "an empty cell stays white");
   end Check_Compose;

   Files : constant Hostkit.String_Vectors.Vector :=
     Hostkit.String_Vectors."&" (Hostkit.String_Vectors.Empty_Vector, To_Unbounded_String ("a.pdf"));

   --  lp's arguments for each kind of file.
   procedure Check_Arguments is
      Job : P.Options;
      Lines : Hostkit.String_Vectors.Vector;
   begin
      Job := (Paper => HP.A5, Orientation => HP.Landscape, Per_Sheet => 4, Actual_Size => True, others => <>);
      Lines := P.Arguments (Job, "", "", Files);
      Assert (Has (Lines, "media=A5") and then Has (Lines, "orientation-requested=4")
              and then Has (Lines, "number-up=4") and then Has (Lines, "number-up-layout=lrtb")
              and then Has (Lines, "print-scaling=none")
              and then not Has (Lines, "fit-to-page") and then not Has (Lines, "ppi=300"), "layout options for a PDF");
      Assert (Has (P.Arguments (Job, "", "", Files, P.Page_Pictures), "ppi=300"), "pictures at their own size");
      Lines := P.Arguments (Job, "", "", Files, P.Sheet_Pictures);
      Assert (Has (Lines, "media=A5") and then Has (Lines, "fit-to-page") and then not Has (Lines, "number-up=4")
              and then not Has (Lines, "orientation-requested=4"), "sheets already laid out");
      Job := (Per_Sheet => 5, others => <>);
      Assert (P.Sheet_Count (Job) = 1 and then not Has (P.Arguments (Job, "", "", Files), "number-up=5"),
              "a count the dialog does not offer");
      Job := (Booklet => True, Per_Sheet => 9, others => <>);
      Assert (P.Sheet_Count (Job) = 2 and then P.As_Sheets (Job, Hostkit.Host.Linux)
              and then Has (P.Arguments (Job, "", "", Files, P.Sheet_Pictures), "sides=two-sided-short-edge"),
              "a booklet's count and sides");
      Assert (P.As_Sheets ((others => <>), Hostkit.Host.Windows) and then not P.As_Sheets ((others => <>),
              Hostkit.Host.Linux), "where sheets are put together");
   end Check_Arguments;

   Job : P.Options;
   Lines : Hostkit.String_Vectors.Vector;
   Empty : constant Copies.Fill_Vectors.Vector := Copies.Fill_Vectors.Empty_Vector;
begin
   Assert (F.Write (Black, Document), "layout fixture");
   Check_Pure;
   Check_Compose;
   Check_Arguments;
   P.Spooler := To_Unbounded_String (Spooler);
   Ada.Environment_Variables.Set ("FAKE_SPOOLER_LOG", Log);
   Ada.Environment_Variables.Set ("FAKE_SPOOLER_EXIT", "0");
   --  A booklet of three pages: one sheet, so two sides, as pictures.
   Reset_Spool;
   Job := (Booklet => True, Marks => False, others => <>);
   Assert (P.Print (Inspect (Black), Black, Job, Empty, "Booklet", Hostkit.Host.Linux) = Ready, "a booklet printed");
   Lines := Logged;
   Assert (D.Exists (Spool & "/spooled-2.png") and then not D.Exists (Spool & "/spooled-3.png")
           and then Has (Lines, "sides=two-sided-short-edge") and then not Has (Lines, Black),
           "a booklet's two sides as pictures");
   --  Two pages a sheet of a page list: the chosen pages as their own PDF, without page-ranges.
   Reset_Spool;
   Job := (Pages => To_Unbounded_String ("3,1"), Per_Sheet => 2, Marks => False, others => <>);
   Assert (P.Print (Inspect (Black), Black, Job, Empty, "Two up", Hostkit.Host.Linux) = Ready, "two a sheet");
   Lines := Logged;
   Assert (Has (Lines, "number-up=2") and then not Has (Lines, "page-ranges=3,1") and then not Has (Lines, Black),
           "the chosen pages handed over on their own");
   declare
      Doc : Pdflib.Documents.Document;
   begin
      Pdflib.Documents.Open_File (Doc, Spool & "/spooled-1.pdf", Pdflib.Limits.Default_Profile, Code, Repair => False);
      Assert (Code = Pdflib.Success and then Pdflib.Pages.Count (Doc) = 2, "the chosen pages' PDF");
   end;
   D.Delete_Tree (Spool);
end Check_Print_Layout;
