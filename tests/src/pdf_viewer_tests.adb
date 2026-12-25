with Limit_Checks;
with Workflow_Checks;
with Corpus_Checks;
with Access_Checks;
with State_Checks;
with Text_Checks;
with Navigation_Checks;
with Desktop_Checks;
with Layout_Checks;
with Session_Checks;
with Check_Sources;
with Ada.Command_Line;
with AUnit.Assertions; use AUnit.Assertions;
with AUnit.Reporter.Text;
with AUnit.Run;
with AUnit.Test_Caller;
with AUnit.Test_Fixtures;
with AUnit.Test_Suites;
with Pdf_Viewer; use Pdf_Viewer;
with Fixture_PDFs;
with Pdflib; use Pdflib;
with Pdflib.Diagnostics;
with Pdflib.Display_Lists;
with Pdflib.Documents;
with Pdflib.Limits;
with Pdflib.Pages;
with Pdflib.Rendering;

procedure Pdf_Viewer_Tests is
   use type AUnit.Status;
   type Context is new AUnit.Test_Fixtures.Test_Fixture with null record;
   package Caller is new AUnit.Test_Caller (Context);

   procedure Commands (T : in out Context) is
      pragma Unreferenced (T);
   begin
      Assert (Parse ("--help") = Help and then Parse ("--version") = Version, "information");
      Assert (Parse ("--headless-smoke") = Smoke and then Parse ("--headless-gui") = Headless, "headless");
      Assert (Parse ("--live-smoke") = Live, "live");
      Assert (Parse ("--password") = Invalid and then Parse ("") = Invalid, "reject unsupported arguments");
      Assert (Run (Smoke) = 0, "localized catalogue");
   end Commands;

   procedure Draw (T : in out Context) is
      pragma Unreferenced (T);
   begin
      Assert (Run (Headless) = 0, "nonempty glyph batch");
   end Draw;

   procedure Document (T : in out Context) is
      pragma Unreferenced (T);
      use type Rendering.Pixel_Value;
      Source : Byte_Array := Fixture_PDFs.Fixed;
      Doc : Documents.Document;
      List : Display_Lists.Display_List;
      Surface : Rendering.Surface;
      Log : Diagnostics.Diagnostic_List;
      Result : Status;
   begin
      Doc.Open_Memory (Source, Limits.Default_Profile, Result, Repair => False);
      Assert (Result = Success and then Pages.Count (Doc) = 1 and then not Doc.Was_Repaired, "strict page");
      Source := [others => 0];
      List.Build (Doc, 1, Log, Result);
      Assert (Result = Success and then List.Is_Complete, "owned bytes");
      Doc.Close;
      Rendering.Render (List, 144.0, Surface, Log, Result);
      Assert (Result = Success and then not Doc.Is_Open, "immutable list");
      Assert (Surface.Pixel (40, 20) = (255, 0, 0, 255) and then Surface.Pixel (59, 29) = (255, 0, 0, 255)
              and then Surface.Pixel (60, 30) = (others => 255), "fixed appearance");
   end Document;

   procedure Sources (T : in out Context) is
      pragma Unreferenced (T);
   begin
      Check_Sources;
   end Sources;

   procedure Sessions (T : in out Context) is
      pragma Unreferenced (T);
   begin
      Session_Checks;
   end Sessions;

   procedure Layout (T : in out Context) is
      pragma Unreferenced (T);
   begin
      Layout_Checks;
   end Layout;

   procedure Navigation_Data (T : in out Context) is
      pragma Unreferenced (T);
   begin
      Navigation_Checks;
   end Navigation_Data;

   procedure Unicode_Text (T : in out Context) is
      pragma Unreferenced (T);
   begin
      Text_Checks;
   end Unicode_Text;

   procedure Local_State (T : in out Context) is
      pragma Unreferenced (T);
   begin
      State_Checks;
   end Local_State;

   procedure Accessibility (T : in out Context) is
      pragma Unreferenced (T);
   begin
      Access_Checks;
   end Accessibility;

   procedure Corpus (T : in out Context) is
      pragma Unreferenced (T);
   begin
      Corpus_Checks;
      Limit_Checks;
   end Corpus;

   procedure Workflows (T : in out Context) is
      pragma Unreferenced (T);
   begin
      Workflow_Checks;
   end Workflows;

   procedure Desktop_Frames (T : in out Context) is
      pragma Unreferenced (T);
   begin
      Desktop_Checks;
   end Desktop_Frames;

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      S : constant AUnit.Test_Suites.Access_Test_Suite := AUnit.Test_Suites.New_Suite;
   begin
      S.Add_Test (Caller.Create ("A00-01 commands", Commands'Access));
      S.Add_Test (Caller.Create ("A00-01 empty desktop", Draw'Access));
      S.Add_Test (Caller.Create ("A00-02 owned source and fixed appearance", Document'Access));
      S.Add_Test (Caller.Create ("A01-05 source replacement and mutation", Sources'Access));
      S.Add_Test (Caller.Create ("A02 sessions, admission, permissions and shutdown", Sessions'Access));
      S.Add_Test (Caller.Create ("A03 transforms, tile pixels and cache lifetime", Layout'Access));
      S.Add_Test (Caller.Create ("A04 reader frames and input", Desktop_Frames'Access));
      S.Add_Test (Caller.Create ("A05 navigation and inert features", Navigation_Data'Access));
      S.Add_Test (Caller.Create ("A06 text ranges and search", Unicode_Text'Access));
      S.Add_Test (Caller.Create ("A07 local state and export", Local_State'Access));
      S.Add_Test (Caller.Create ("A08 localization and accessibility", Accessibility'Access));
      S.Add_Test (Caller.Create ("A09 document corpus and resource limits", Corpus'Access));
      S.Add_Test (Caller.Create ("A09 keyboard, pointer and export", Workflows'Access));
      return S;
   end Suite;
   function Execute is new AUnit.Run.Test_Runner_With_Status (Suite);
   Reporter : AUnit.Reporter.Text.Text_Reporter;
begin
   if Execute (Reporter) /= AUnit.Success then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Pdf_Viewer_Tests;
