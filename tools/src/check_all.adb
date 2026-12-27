with Ada.Directories;
with GNAT.OS_Lib;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with Project_Tools.Files;
with Project_Tools.Lanes;
with Project_Tools.Processes; use Project_Tools.Processes;

--  The viewer's gate: tools/bin/check_all [--fresh] [--only WORD ...], from the root. --only runs just the
--  steps whose label contains one of the words. The test step is skipped while its inputs (the viewer's and
--  its sibling crates' sources, the tests and their fixtures) are those it last passed with, as recorded in
--  obj/gate-stamps; --fresh runs it anyway.
procedure Check_All is
   Alr : constant String := Locate_Command ("alr");
   App : constant String := "./bin/pdf_viewer";
   Probe : constant String := "./tools/bin/probe_pdf";

   function Foreign_Symbol (Data : Ada.Strings.Unbounded.Unbounded_String) return Boolean is
     (Index (Data, " FPDF_") /= 0 or else Index (Data, " fz_new_context") /= 0
      or else Index (Data, " inflateInit_") /= 0 or else Index (Data, " inflateInit2_") /= 0
      or else Index (Data, " zlibVersion") /= 0 or else Index (Data, " deflateInit_") /= 0);
   function Foreign (Data : Ada.Strings.Unbounded.Unbounded_String) return Boolean is
     (Index (Data, "libz.so") /= 0 or else Index (Data, "libz.a") /= 0
      or else Index (Data, "libpoppler") /= 0 or else Index (Data, "libpdfium") /= 0
      or else Index (Data, "libmupdf") /= 0 or else Index (Data, "libgs.so") /= 0
      or else Index (Data, "libqpdf") /= 0 or else Index (Data, "libopenjp2") /= 0
      or else Index (Data, "libjbig2dec") /= 0 or else Index (Data, "libjpeg") /= 0
      or else Index (Data, "libfreetype") /= 0 or else Index (Data, "libcairo") /= 0
      or else Foreign_Symbol (Data));

   --  nm can produce more than an entire task stack. Read one symbol at a time.
   procedure Audit_Symbols (Path : String; Require_PDF : Boolean) is
      package OS renames GNAT.OS_Lib;
      use type OS.File_Descriptor;
      FD : OS.File_Descriptor := OS.Invalid_FD;
      Name : OS.String_Access;
      Args : OS.Argument_List := [new String'("-g"), new String'(Path)];
      Input : Ada.Text_IO.File_Type;
      Status : Integer;
      Any, Native_PDF, Native_Zlib, Created : Boolean := False;

      procedure Cleanup is
      begin
         for Arg of Args loop
            OS.Free (Arg);
         end loop;
         if FD /= OS.Invalid_FD then
            OS.Close (FD);
            FD := OS.Invalid_FD;
         end if;
         if Ada.Text_IO.Is_Open (Input) then
            Ada.Text_IO.Close (Input);
         end if;
         if Created then
            Created := False;
            Ada.Directories.Delete_File (Name.all);
         end if;
         OS.Free (Name);
      end Cleanup;
   begin
      OS.Create_Temp_File (FD, Name);
      Created := FD /= OS.Invalid_FD;
      if not Created then
         raise Program_Error with "symbol audit scratch";
      end if;
      OS.Spawn (Locate_Command ("nm"), Args, FD, Status, Err_To_Out => False);
      OS.Close (FD);
      FD := OS.Invalid_FD;
      if Status /= 0 then
         raise Program_Error with "nm " & Path;
      end if;
      Ada.Text_IO.Open (Input, Ada.Text_IO.In_File, Name.all);
      while not Ada.Text_IO.End_Of_File (Input) loop
         declare
            Line : constant Ada.Strings.Unbounded.Unbounded_String :=
              To_Unbounded_String (Ada.Text_IO.Get_Line (Input));
         begin
            if Foreign (Line) then
               raise Program_Error with "foreign symbol " & To_String (Line);
            end if;
            Any := True;
            Native_PDF := Native_PDF or else Index (Line, " T pdflib__documents__open_file") /= 0;
            Native_Zlib := Native_Zlib or else Index (Line, " T zlib__") /= 0;
         end;
      end loop;
      if not Any or else (Require_PDF and then not (Native_PDF and then Native_Zlib)) then
         raise Program_Error with "native symbol check " & Path;
      end if;
      Cleanup;
   exception
      when others =>  --  AQ: audited exception boundary. Close the symbol listing and propagate.
         Cleanup;
         raise;
   end Audit_Symbols;

   procedure Audit (Path : String; Require_PDF : Boolean) is
      Dynamic : constant Captured_Process :=
        Capture ("ELF dependencies", ".", Locate_Command ("readelf"), Arguments ([Argument ("-d"), Argument (Path)]));
   begin
      Audit_Symbols (Path, Require_PDF);
      if Dynamic.Status /= 0 or else Index (Dynamic.Output, "NEEDED") = 0 or else Foreign (Dynamic.Output)
      then
         raise Program_Error with "link audit " & Path;
      end if;
      Ada.Text_IO.Put_Line ("PASS link audit " & Path);
   end Audit;

   Stamps : constant String := "obj/gate-stamps/";

   --  The crates the viewer builds on, by their folder beside this one.
   Siblings : constant Argument_Items :=
     [Argument ("pdflib"), Argument ("jpeglib"), Argument ("giflib"), Argument ("imagelib"), Argument ("tomllib"),
      Argument ("jsonlib"), Argument ("textrender"), Argument ("guikit"), Argument ("hostkit"),
      Argument ("humanize"), Argument ("a11ykit"), Argument ("zlib"), Argument ("cryptolib"), Argument ("messages"),
      Argument ("i18n"), Argument ("httpclient"), Argument ("ssllib"), Argument ("truststores"),
      Argument ("videolib"), Argument ("audiolib")];

   --  The inputs of the test suite: the viewer, its tests and fixtures, and the crates it builds on.
   function Test_Print return String is
      Items : Project_Tools.Files.Path_List (1 .. Siblings'Length + 7);
   begin
      Items (1 .. 7) :=
        [Argument ("src"), Argument ("share"), Argument ("pdf_viewer.gpr"), Argument ("alire.toml"),
         Argument ("tests/src"), Argument ("tests/fixtures"), Argument ("tests/alire.toml")];
      for Number in Siblings'Range loop
         Items (7 + Number - Siblings'First + 1) := "../" & Siblings (Number) & "/src";
      end loop;
      return Project_Tools.Lanes.Fingerprint (Items);
   end Test_Print;

   --  Runs a step unless --only leaves it out, or, with a Stamp, while its inputs (of fingerprint Print) are
   --  those it last passed with. A failing step raises, as Run does.
   procedure Step
     (Label   : String;
      Dir     : String;
      Program : String;
      Args    : Argument_Vectors.Vector;
      Stamp   : String := "";
      Print   : String := "") is
   begin
      if not Project_Tools.Lanes.Selected (Label)
        or else Project_Tools.Lanes.Unchanged (Label, (if Stamp = "" then "" else Stamps & Stamp), Print)
      then
         return;
      end if;
      Project_Tools.Lanes.Remember ((if Stamp = "" then "" else Stamps & Stamp), Print, Passed => False);
      Run (Label, Dir, Program, Args);
      Project_Tools.Lanes.Remember ((if Stamp = "" then "" else Stamps & Stamp), Print, Passed => True);
   end Step;

   function Wanted (Label : String) return Boolean renames Project_Tools.Lanes.Selected;

   procedure Smoke (Switch : String) is
   begin
      Step (Switch, ".", App, Arguments ([Argument (Switch)]));
   end Smoke;
begin
   Step ("compiler", ".", Alr, Arguments ([Argument ("exec"), Argument ("--"), Argument ("gnatls"),
                                         Argument ("--version")]));
   Step ("build", ".", Alr, Arguments ([Argument ("-n"), Argument ("build")]));
   Step ("test", ".", Alr, Arguments ([Argument ("-n"), Argument ("test")]), "tests", Test_Print);
   Step ("tools", "tools", Alr, Arguments ([Argument ("-n"), Argument ("build")]));
   Smoke ("--version");
   Smoke ("--help");
   Smoke ("--headless-smoke");
   Smoke ("--headless-gui");
   Step ("fixture drift", ".", "./tools/bin/make_fixture", Arguments ([Argument ("--check")]));
   Step ("reader", ".", App, Arguments ([Argument ("--headless-gui"), Argument ("tests/fixtures/basic.pdf")]));
   declare
      Damaged : constant String := "../pdflib/tests/fixtures/structure/damaged_encrypted.pdf";
      Plain : constant String := "../pdflib/tests/fixtures/encryption/office-calc-plain.pdf";
   begin
      Step ("strict open", ".", App, Arguments ([Argument ("--check"), Argument (Plain)]));
      Step ("repair open", ".", App, Arguments ([Argument ("--check-repair"), Argument (Damaged)]));
      if Wanted ("reject damaged in strict mode") and then Run_Status ("reject damaged in strict mode", ".", App,
                     Arguments ([Argument ("--check"), Argument (Damaged), Argument (Plain)])) /= 1
      then
         raise Program_Error with "mixed structural check";
      end if;
   end;
   if Wanted ("reject unknown")
     and then Run_Status ("reject unknown", ".", App, Arguments ([Argument ("--unknown")])) /= 1
   then
      raise Program_Error with "CLI rejection";
   end if;
   if not Foreign (To_Unbounded_String ("NEEDED [libz.so.1]"))
     or else not Foreign (To_Unbounded_String ("NEEDED [libpoppler.so]"))
     or else not Foreign (To_Unbounded_String ("T FPDF_LoadDocument"))
   then
      raise Program_Error with "audit negative control";
   end if;
   if Wanted ("link audit") then
      Audit (App, True);
      Audit ("./tests/bin/pdf_viewer_tests", True);
      Audit (Probe, True);
      Audit ("./tools/bin/probe_vulkan", False);
   end if;
   Step ("bounded worker stress", ".", "./tools/bin/soak", Arguments ([Argument ("3")]));
   Step ("public PDF and presentation probes", ".", Probe, No_Arguments);
   if Wanted ("Vulkan headless swapchain") then
      case Run_Status ("Vulkan headless swapchain", ".", "./tools/bin/probe_vulkan", No_Arguments) is
         when 0 => null;
         when 77 => Ada.Text_IO.Put_Line ("SKIP VK_EXT_headless_surface unavailable");
         when others => raise Program_Error with "Vulkan swapchain probe";
      end case;
   end if;
   if Wanted ("live frame") then
      case Run_Status ("live frame", ".", App, Arguments ([Argument ("--live-smoke")])) is
         when 0 => Ada.Text_IO.Put_Line ("PASS live frame");
         when 77 => Ada.Text_IO.Put_Line ("SKIP live frame, unverified");
         when others => raise Program_Error with "live frame";
      end case;
   end if;
end Check_All;
