with Ada.Command_Line;
with Ada.Strings.Unbounded;
with Ada.Text_IO; use Ada.Text_IO;
with Pdf_Viewer_Config;
with Ada.Environment_Variables;
with Ada.Directories;
with Project_Tools.Release_Checks;
with Jsonlib.Serializers;
with Project_Tools.Files; use Project_Tools.Files;
with Project_Tools.Processes; use Project_Tools.Processes;

procedure Release_Report is
   package U renames Ada.Strings.Unbounded;
   Validate : constant Boolean := Has_Argument ("--validate");
   Alr : constant String := Locate_Command ("alr");
   Fixture : constant String := "tests/fixtures/basic.pdf";
   Base : constant String := "obj/package/pdf_viewer-" & Pdf_Viewer_Config.Crate_Version & "-linux/";
   Platform : constant String := Pdf_Viewer_Config.Alire_Host_OS & "-" & Pdf_Viewer_Config.Alire_Host_Arch;
   function Tool (Variable, Default : String) return String is
     (Ada.Environment_Variables.Value (Variable, Default));
   Failed : Boolean := False;
   First : Boolean := True;
   procedure Gate (ID, Status, Evidence : String; Code : Integer := -1) is
   begin
      if not First then
         Put_Line (",");
      end if;
      First := False;
      Failed := Failed or else Status /= "passed";
      Put ("    {""id"": """ & ID & """, ""required"": true, ""status"": """ & Status
           & """, ""evidence"": """ & Jsonlib.Serializers.Escape (Evidence) & """");
      if Code >= 0 then
         Put (", ""exit_code"":" & Code'Image);
      end if;
      Put ("}");
      Flush;
   end Gate;

   procedure Probe (ID, Dir, Program : String; Args : Argument_Vectors.Vector := No_Arguments;
                    Extended : Boolean := False) is
      Cmd : U.Unbounded_String := Argument (Dir & " $ " & (if Program = Alr then "alr" else Program));
      Log : constant String := "obj/" & ID & ".log";
      Child : Captured_Process;
   begin
      for A of Args loop
         U.Append (Cmd, " " & U.To_String (A));
      end loop;
      if Extended and then not Validate then
         Gate (ID, "unverified", "requires --validate for " & U.To_String (Cmd));
      elsif Program = "" or else not File_Exists
        ((if Program (Program'First) = '/' then Program else Dir & "/" & Program))
      then
         Gate (ID, "missing", U.To_String (Cmd));
      else
         Child := Capture (ID, Dir, Program, Args);
         Write_Text_File (Log, U.To_String (Child.Output));
         if Child.Status = 77 then
            Gate (ID, "skipped", "unavailable host for " & U.To_String (Cmd), Child.Status);
         else
            Gate (ID, (if Child.Status = 0 then "passed" else "failed"),
                  U.To_String (Cmd) & " > " & Log, Child.Status);
         end if;
      end if;
   exception
      when Program_Error | Name_Error | Use_Error | Device_Error | End_Error | Data_Error =>
         Gate (ID, "failed", "could not capture " & U.To_String (Cmd));
   end Probe;

   procedure Quality is separate;

   procedure Build (ID, Dir : String) is
   begin
      Probe (ID, Dir, Alr, Arguments ([Argument ("-n"), Argument ("build"),
             Argument ("--profiles=*=release")]), True);
   end Build;

   use type Ada.Directories.File_Size;
   procedure Attestation (ID : String) is
      Report : constant String := "obj/evidence/" & ID & ".txt";
      File : constant String := Base & "bin/pdf_viewer";
      Log : constant String := "obj/evidence/" & ID & ".log";
      function Digest (Name : String) return String renames Project_Tools.Release_Checks.FNV1A64;
   begin
      if not File_Exists (Report) or else not File_Exists (File) or else not File_Exists (Log) then
         Gate (ID, "missing", Report & " and " & Log);
         return;
      end if;
      declare
         Binary : constant String := Digest (File);
         Trace : constant String := Digest (Log);
         Expected : constant String := "id=" & ID & ASCII.LF & "platform=" & Platform & ASCII.LF
           & "binary=" & Binary & ASCII.LF & "log=" & Trace & ASCII.LF & "status=passed" & ASCII.LF;
      begin
         Gate (ID, (if Binary /= "0000000000000000" and then Trace /= "0000000000000000"
                    and then Ada.Directories.Size (Log) > 0 and then Read_Raw_File (Report) = Expected
                    then "passed" else "failed"), Report & " and " & Log);
      end;
   exception
      when Name_Error | Use_Error | Device_Error | End_Error | Data_Error | Constraint_Error =>
         Gate (ID, "failed", Report);
   end Attestation;
begin
   Put_Line ("{""tool"": ""pdf_viewer release_report"", ""schema"": 1, ""platform"": """
             & Pdf_Viewer_Config.Alire_Host_OS & "-" & Pdf_Viewer_Config.Alire_Host_Arch & """, ""release_gates"": [");
   Probe ("run_fixture_validation", ".", "./tools/bin/make_fixture", Arguments ([Argument ("--check")]));
   Probe ("development", ".", "./tools/bin/check_all", Extended => True);
   Probe ("coverage", ".", "./tools/bin/check_coverage", Extended => True);
   Probe ("coverage_evidence", ".", Tool ("COVERAGE_WRITER", "../pdflib/tools/evidence/bin/write_coverage_evidence"),
          Arguments ([Argument (Ada.Directories.Current_Directory)]), True);
   Probe ("flow", ".", Alr, Arguments ([Argument ("exec"), Argument ("--"), Argument ("gnatprove"),
          Argument ("-Ppdf_viewer_spark.gpr"), Argument ("--mode=flow"),
          Argument ("-u"), Argument ("viewer_limits.ads")]),
          True);
   Probe ("run_gnatprove", ".", Alr, Arguments ([Argument ("exec"), Argument ("--"), Argument ("gnatprove"),
          Argument ("-Ppdf_viewer_spark.gpr"), Argument ("--mode=prove"), Argument ("--level=1"),
          Argument ("--checks-as-errors=on"),
          Argument ("-u"), Argument ("viewer_limits.ads")]), True);
   Probe ("generate_docs", ".", Alr, Arguments ([Argument ("exec"), Argument ("--"), Argument ("gnatdoc"),
          Argument ("-Ppdf_viewer.gpr"), Argument ("--generate"), Argument ("public"), Argument ("--warnings"),
          Argument ("--style"), Argument ("leading"), Argument ("--backend"), Argument ("html"), Argument ("-O"),
          Argument ("obj/pdf_viewer-api")]), True);
   Gate ("api_index", (if File_Exists ("obj/pdf_viewer-api/index.html") then "passed" else "missing"),
         "obj/pdf_viewer-api/index.html");
   Build ("build_full_graph_release", ".");
   Build ("build_tests_release", "tests");
   Build ("build_tools_release", "tools");
   Probe ("run_aunit_suite", "tests", "./bin/pdf_viewer_tests");
   Probe ("run_localization_coverage", ".", "./bin/pdf_viewer", Arguments ([Argument ("--headless-smoke")]));
   Probe ("run_integration_tests", ".", "./bin/pdf_viewer", Arguments ([Argument ("--check"), Argument (Fixture)]));
   Probe ("run_reader_commands", ".", "./bin/pdf_viewer",
          Arguments ([Argument ("--headless-gui"), Argument (Fixture)]));
   Probe ("run_vulkan", ".", "./tools/bin/probe_vulkan");
   Probe ("native_pdf", ".", "./tools/bin/probe_pdf");
   Probe ("desktop_entry", ".", Locate_Command ("desktop-file-validate"),
          Arguments ([Argument ("share/applications/pdf_viewer.desktop")]));
   Probe ("prepare_package", ".", "./tools/bin/package_release", Extended => True);
   Probe ("verify_package", ".", "./tools/bin/package_release", Arguments ([Argument ("--check")]));
   Probe ("run_packaged_smoke_test", ".", Base & "bin/pdf_viewer",
          Arguments ([Argument ("--headless-gui"), Argument (Fixture)]));
   Probe ("run_live_smoke", ".", Base & "bin/pdf_viewer", Arguments ([Argument ("--live-smoke"), Argument (Fixture)]));
   Attestation ("platform_accessibility");
   Attestation ("file_association");
   Attestation ("platform_input");
   Probe ("pdflib_release", "../pdflib", "./tools/bin/check_all",
          Arguments ([Argument ("--release")]), True);
   Quality;
   Attestation ("pdflib_quality");
   Probe ("long_stress", ".", "./tools/bin/soak", Arguments ([Argument ("7200")]), True);
   New_Line;
   Put_Line ("  ], ""status"": """ & (if Failed then "failed" else "ready") & """}");
   if Has_Argument ("--check") and then Failed then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Release_Report;
