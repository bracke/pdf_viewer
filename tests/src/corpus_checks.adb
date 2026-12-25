with Ada.Directories;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Real_Time; use Ada.Real_Time;
with AUnit.Assertions; use AUnit.Assertions;
with Viewer_Files;
with Viewer_Sessions; use Viewer_Sessions;
with Viewer_Layout;
with Viewer_Text;
with Pdflib; use Pdflib;
with Pdflib.Diagnostics;
with Pdflib.Display_Lists;
with Pdflib.Pages;
with Pdflib.Rendering;
with Pdflib.Testing.Corpus;
procedure Corpus_Checks is
   package C renames Testing.Corpus;
   package D renames Ada.Directories;
   Root : constant String := (if D.Exists ("share/fonts") then "" else "../");
   Fixtures : constant String := Root & "../pdflib/tests/fixtures/";
   App : Controller;
   Id : Session_Id;
   Code : Status;
   Expected : C.Page_Outcome;
   Painted, Extracted : Boolean;
   Visited : Natural := 0;
   procedure Compare
     (Version : Stamp; Request : Tile_Request; Page : Pages.Page_Descriptor;
      Mapping : Viewer_Layout.Placement; Image : Rendering.Surface; Outcome : Status;
      Quality : Diagnostics.Quality_Flags; Fixed : Boolean)
   is
      pragma Unreferenced (Quality, Fixed);
      File : constant String := To_String (Expected.Document);
      Name : constant String := File (1 .. File'Last - 4) & "-" & Ada.Strings.Fixed.Trim
        (Expected.Page'Image, Ada.Strings.Both) & ".pgm";
      Data : constant String := To_String (Viewer_Files.Read (Fixtures & "corpus/baselines/" & Name));
      Header : constant String := C.To_PGM ("", Image.Width, Image.Height);
      K : Natural := Header'Length;
      Error, Large : Natural := 0;
   begin
      Assert (Version.Id = Id and then Outcome = Expected.Best and then Page.Index = Request.Page
              and then Mapping.Width = Image.Width and then Mapping.Height = Image.Height, "tile extent " & Name);
      Assert (Data'Length = K + Image.Width * Image.Height and then Data (1 .. K) = Header, "golden size " & Name);
      for Y in 0 .. Image.Height - 1 loop
         for X in 0 .. Image.Width - 1 loop
            declare
               P : constant Rendering.Pixel_Value := Image.Pixel (X, Y);
               Gray : constant Natural := (299 * Natural (P.R) + 587 * Natural (P.G) + 114 * Natural (P.B) + 500)
                 / 1000;
               Diff : constant Natural := abs (Gray - Character'Pos (Data (K + 1)));
            begin
               K := K + 1;
               Error := Error + Diff;
               if Diff > 32 then
                  Large := Large + 1;
               end if;
            end;
         end loop;
      end loop;
      Assert (Long_Float (Error) <= C.Mean_Tolerance * Long_Float (Image.Width * Image.Height)
              and then Long_Float (Large) <= C.Pixel_Tolerance * Long_Float (Image.Width * Image.Height),
              "pixel baseline " & Name);
      Painted := True;
   end Compare;
   procedure Content (Version : Stamp; Value : Viewer_Text.Reply) is
      Lines : constant String := To_String (Expected.Lines) & "|";
      First, At_Text : Positive := 1;
   begin
      Assert (Version.Id = Id and then Value.Code = Success and then Value.Partial = (Expected.Text /= Success),
              To_String (Expected.Document) & " text " & Value.Code'Image);
      for I in Lines'Range loop
         if Lines (I) = '|' then
            declare
               Pattern : constant String := Lines (First .. I - 1);
               Pos : constant Natural := Index (Value.Content, Pattern, At_Text);
            begin
               Assert (Pos > 0, "missing " & Pattern & " in " & To_String (Expected.Document));
               At_Text := Pos + Pattern'Length;
               First := I + 1;
            end;
         end if;
      end loop;
      Extracted := True;
   end Content;
   procedure Drain is
      Deadline : constant Time := Clock + Seconds (30);
   begin
      while Pending (App) > 0 loop
         Poll (App, Display => Compare'Access, Text_Ready => Content'Access);
         Assert (Clock < Deadline, "corpus timeout");
         delay 0.001;
      end loop;
   end Drain;
   procedure Release is
   begin
      Close (App, Id);
      Drain;
      Assert (Resources (App).Library_Bytes = 0 and then Resources (App).Preview_Bytes = 0, "released");
   end Release;
   procedure Exercise (Item : D.Directory_Entry_Type) is
   begin
      for Repair in Boolean loop
         Open (App, D.Full_Name (Item), Id, Code, Repair);
         Drain;
         Assert (Inspect (App, Id).Result /= Internal_Error and then not Inspect (App, Id).Busy, "bounded outcome");
         if Inspect (App, Id).Pages > 0 then
            Describe (App, Id, 1, Code, Details => True);
            Preview (App, Id, 1, 64, Code);
            Drain;
            Assert (Inspect (App, Id).Result /= Internal_Error, "bounded preview");
         end if;
         Release;
         Visited := Visited + 1;
      end loop;
   end Exercise;
begin
   Start (App, Root & "share/fonts/urw-base35", Code);
   Assert (Code = Success, "corpus session");
   for Page of C.Outcomes loop
      Expected := Page;
      Painted := False;
      Extracted := False;
      Open (App, Fixtures & "corpus/" & To_String (Page.Document), Id, Code);
      Drain;
      Assert (Inspect (App, Id).Pages >= Page.Page, "corpus open");
      Request_Tile (App, Id, (Page => Page.Page, Factor => 0.25, Mode => Display_Lists.Best_Effort,
                    others => <>), Code);
      Request_Text (App, Id, (Kind => Viewer_Text.Select_Range, First => (Page => Page.Page, others => <>),
                    Last => (Page => Page.Page, Position => 0, others => <>), others => <>), Code);
      Drain;
      Assert (Painted and then Extracted, "corpus results");
      Release;
   end loop;
   D.Search (Fixtures & "structure", "*.pdf", [D.Ordinary_File => True, others => False], Exercise'Access);
   D.Search (Fixtures & "fuzz", "*.pdf", [D.Ordinary_File => True, others => False], Exercise'Access);
   Assert (Visited >= 50, "strict and recovery regressions");
   Shutdown (App);
end Corpus_Checks;
