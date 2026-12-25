with Ada.Directories; use Ada.Directories;
with Ada.Environment_Variables;
with Ada.Strings.Unbounded;
with Ada.Text_IO;
with Project_Tools.Files;
with Project_Tools.Gcov; use Project_Tools.Gcov;
with Project_Tools.Processes; use Project_Tools.Processes;

procedure Check_Coverage is
   Dir : constant String := "obj/coverage";
   Alr : constant String := Locate_Command ("alr");
   Args : Argument_Vectors.Vector := Arguments
     ([Argument ("exec"), Argument ("--"), Argument ("gcov"), Argument ("-n")]);
   Output : Unbounded_String;
   Errors : Natural := 0;

   procedure Reject (Option, Path : String) is
   begin
      if Run_Status ("reject " & Option, ".", "./bin/pdf_viewer",
                     Arguments ([Argument (Option), Argument (Path)])) /= 1
      then
         raise Program_Error with "wrong failure status";
      end if;
   end Reject;
   procedure Reset (Item : Directory_Entry_Type) is
   begin
      Delete_File (Full_Name (Item));
   end Reset;

   procedure Include (Item : Directory_Entry_Type) is
      Base : constant String := Base_Name (Simple_Name (Item));
      Note : constant String := Dir & "/" & Base & ".gcno";
   begin
      if (Extension (Simple_Name (Item)) = "adb" or else not Exists ("src/" & Base & ".adb"))
        and then (Base'Length < 7 or else Base (Base'First .. Base'First + 6) /= "viewer_"
                  or else (for all C of Base => C /= '-'))
      then
         Project_Tools.Files.Require_File (Note, "missing instrumentation");
         Args.Append (Argument (Note));
      end if;
   end Include;
begin
   if Exists ("obj/coverage-lines.txt") then
      Delete_File ("obj/coverage-lines.txt");
   end if;
   Ada.Environment_Variables.Set ("LC_ALL", "C");
   Ada.Environment_Variables.Set ("PDF_VIEWER_COVERAGE", "on");
   if Exists (Dir) then
      Search (Dir, "*.gcda", [Ordinary_File => True, others => False], Reset'Access);
   end if;
   declare
      Build : constant Argument_Vectors.Vector :=
        Arguments ([Argument ("-n"), Argument ("build"), Argument ("--profiles=*=development")]);
   begin
      Run ("instrument", ".", Alr, Build);
      Run ("instrument tests", "tests", Alr, Build);
   end;
   Run ("test", "tests", "./bin/pdf_viewer_tests", No_Arguments);
   Run ("catalogue", ".", "./bin/pdf_viewer", Arguments ([Argument ("--headless-smoke")]));
   Run ("render", ".", "./bin/pdf_viewer",
        Arguments ([Argument ("--headless-gui"), Argument ("tests/fixtures/basic.pdf")]));
   Run ("commands", ".", "./bin/pdf_viewer",
        Arguments ([Argument ("--check-repair"), Argument ("tests/fixtures/basic.pdf")]));
   Run ("help", ".", "./bin/pdf_viewer", Arguments ([Argument ("--help")]));
   Run ("version", ".", "./bin/pdf_viewer", Arguments ([Argument ("--version")]));
   Run ("empty", ".", "./bin/pdf_viewer", Arguments ([Argument ("--headless-gui")]));
   Run ("fixture", ".", "./bin/pdf_viewer", Arguments ([Argument ("--check"), Argument ("tests/fixtures/basic.pdf")]));
   if Run_Status ("missing input", ".", "./bin/pdf_viewer",
                  Arguments ([Argument ("--check"), Argument ("obj/absent")])) /= 1
   then
      raise Program_Error with "wrong failure status";
   end if;
   Reject ("--check", "--unknown");
   Reject ("--headless-gui", "-file");
   Reject ("--check", "../pdflib/tests/fixtures/encryption/office-calc-aes-256.pdf");
   Reject ("--check", "../pdflib/tests/fixtures/structure/damaged_encrypted.pdf");
   Reject ("--headless-gui", "obj/absent");
   Run ("repair warnings", ".", "./bin/pdf_viewer",
        Arguments ([Argument ("--check-repair"),
                    Argument ("../pdflib/tests/fixtures/structure/damaged_encrypted.pdf")]));
   declare
      Live : constant Integer := Run_Status ("available presentation", ".", "./bin/pdf_viewer",
                                             Arguments ([Argument ("--live-smoke")]));
   begin
      if Live not in 0 | 77 then
         raise Program_Error with "window presentation failure";
      end if;
   end;
   Search ("src", "*.ad?", [Ordinary_File => True, others => False], Include'Access);
   Run ("measure", ".", Alr, Args, Output);
   Project_Tools.Files.Write_Text_File ("obj/coverage-units.txt", Ada.Strings.Unbounded.To_String (Output));
   declare
      --  gcov ends with an unlabelled aggregate across all files, including GNAT generics.
      --  Only the preceding per-file records belong in the source-prefix calculation.
      Footer : constant Positive := Ada.Strings.Unbounded.Index
        (Output, ASCII.LF & "Lines executed:", Ada.Strings.Backward);
      Data : constant Coverage_Summary := Parse_Lines_Executed_Output
        (Ada.Strings.Unbounded.Slice (Output, 1, Footer), Current_Directory & "/src/");
   begin
      Ada.Text_IO.Put_Line (Percent_Image (Data) & Covered_Lines (Data)'Image & " /" & Total_Lines (Data)'Image);
      Require_Minimum_Line_Coverage (Errors, Data, 9_000, 1);
      if Errors > 0 then
         raise Program_Error with "viewer line coverage is below 90 percent";
      end if;
      Project_Tools.Files.Write_Text_File
        ("obj/coverage-lines.txt", "covered=" & Covered_Lines (Data)'Image & ASCII.LF &
           "total=" & Total_Lines (Data)'Image & ASCII.LF);
   end;
end Check_Coverage;
