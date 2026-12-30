with Ada.Containers.Vectors;
with Ada.Directories;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with AUnit.Assertions; use AUnit.Assertions;
with Viewer_Sessions;
with Viewer_Chooser;
with Viewer_Desktop; use Viewer_Desktop;
with Viewer_Files;
with Viewer_Settings;
with Fixture_PDFs;
with Glfw.Input.Keys;
with Jsonlib.Documents;
with Jsonlib.Errors;
with Jsonlib.Parsers;
with Guikit.Draw; use Guikit.Draw;
with Messages.Arguments;
with Messages.Result;
with Messages.Runtime;
with Hostkit.Resources;
with Pdflib;

procedure Workflow_Checks is
   package K renames Glfw.Input.Keys;
   package F renames Viewer_Files;
   package D renames Ada.Directories;
   package Settings renames Viewer_Settings;
   Root : constant String := (if D.Exists ("share/fonts") then "" else "../");
   Temp : constant String := "flow-" & F.Random_ID;
   Dir : constant String := Temp & "/state";
   Target : constant String := Temp & "/a.json";
   Files : Viewer_Chooser.Paths.Vector;
   Catalog : Messages.Runtime.Instance;
   Tree : Accessibility_Node_Vectors.Vector;
   Many_Path : constant String := Temp & "/many " & Character'Val (16#C3#) & Character'Val (16#A9#) & ".pdf";
   type Step is record
      Send : Input;
      Name : Unbounded_String;
      Page : Natural := 0;
      Expected : Unbounded_String;
   end record;
   package Steps is new Ada.Containers.Vectors (Positive, Step);
   Plan : Steps.Vector;
   Index : Natural := 0;
   function Text (Key : String) return String is
      Args : Messages.Arguments.Arguments;
      V : constant Messages.Result.Render_Result := Messages.Runtime.Render (Catalog, "en", Key, Args);
   begin
      return Messages.Result.Output_Text (V.Text);
   end Text;
   procedure Press (Key : K.Key; Ctrl : Boolean := False; Shift : Boolean := False;
                    Page : Natural := 0; Expected : String := "") is
   begin
      Plan.Append (Step'(Send => (Key => Key, Primary => Ctrl, Shift => Shift, others => <>),
                         Page => Page, Expected => To_Unbounded_String (Expected), others => <>));
   end Press;
   procedure Alt (Key : K.Key) is
   begin
      Plan.Append (Step'(Send => (Key => Key, Alt => True, others => <>), others => <>));
   end Alt;
   --  Where the first row of the command palette or the file chooser was pressed.
   Row_X, Row_Y : Natural := 0;
   procedure Pointer (Kind : Pointer_Action; X, Y : Integer; Shift : Boolean := False) is
   begin
      Plan.Append (Step'(Send => (Pointer => Kind, X => X, Y => Y, Shift => Shift, others => <>), others => <>));
   end Pointer;
   procedure Click (X, Y : Natural) is
   begin
      Pointer (Down, X, Y);
      Pointer (Up, X, Y);
   end Click;
   --  Press and release on the first row of the command palette or the file chooser, wherever it is drawn.
   procedure Click_Row is
   begin
      Plan.Append (Step'(Send => (Pointer => Down, others => <>), Name => To_Unbounded_String ("@row"), others => <>));
      Plan.Append (Step'(Send => (Pointer => Up, others => <>), Name => To_Unbounded_String ("@row"), others => <>));
   end Click_Row;
   procedure Type_Value (S : String) is
   begin
      for C of S loop
         Plan.Append (Step'(Send => (Character_Input => Wide_Wide_Character'Val (Character'Pos (C)), others => <>),
                            others => <>));
      end loop;
   end Type_Value;
   procedure Menu (Key : String) is
   begin
      Press (K.F1);
      --  Typing the name finds the command, as in Files, wherever it is in the list.
      Type_Value (Text (Key));
      Plan.Append (Step'(Name => To_Unbounded_String (Text (Key)), others => <>));
   end Menu;
   procedure Capture (Nodes : Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   --  Point at the first row of the command palette or the file chooser: found when pressing, the same place when
   --  releasing.
   procedure At_Row (Send : in out Input) is
   begin
      if Send.Pointer = Down then
         Row_X := 0;
         for N of Tree loop
            if N.Role in Role_Menu_Item | Role_List_Item then
               Row_X := N.X + N.Width / 2;
               Row_Y := N.Y + N.Height / 2;
               exit;
            end if;
         end loop;
         Assert (Row_X > 0, "a row of the command palette or the file chooser");
      end if;
      Send.X := Row_X;
      Send.Y := Row_Y;
   end At_Row;
   procedure Observe
     (Active : Viewer_Sessions.Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Input)
   is
      pragma Unreferenced (Active, Quads, Ink);
   begin
      Index := Index + 1;
      if Index > Plan.Last_Index then
         Send := (Stop => True, others => <>);
         return;
      end if;
      declare
         S : Step renames Plan (Index);
      begin
         Assert (S.Page = 0 or else Page = S.Page, "unexpected page" & Page'Image & " step" & Index'Image);
         if Length (S.Expected) > 0 then
            Assert ((for some N of Tree => Ada.Strings.Unbounded.Index (N.Name,
                      (if Element (S.Expected, 1) in '0' .. '9' then To_String (S.Expected)
                       else Text (To_String (S.Expected)))) > 0),
                    "missing " & To_String (S.Expected) & " step" & Index'Image);
         end if;
         Send := S.Send;
         if S.Name = "@row" then
            At_Row (Send);
         elsif S.Name = "@result" then
            for I in 1 .. Tree.Last_Index loop
               if Tree (I).Role = Role_List_Item and then Tree (I).Selected then
                  Send.Activate := I;
                  return;
               end if;
            end loop;
            Assert (False, "selected search result");
         elsif Length (S.Name) /= 0 then
            for I in 1 .. Tree.Last_Index loop
               if Tree (I).Role = Role_Menu_Item and then Tree (I).Name = S.Name and then Tree (I).Enabled then
                  Send.Activate := I;
                  return;
               end if;
            end loop;
            Assert (False, "missing command " & To_String (S.Name) & Index'Image);
         end if;
      end;
   end Observe;
   procedure Sample is
      Bytes : constant Pdflib.Byte_Array := Fixture_PDFs.Navigation_Sample;
      Data : constant String := [for B of Bytes => Character'Val (B)];
      Many : constant Pdflib.Byte_Array := Fixture_PDFs.Repeated;
      Repeated : constant String := [for B of Many => Character'Val (B)];
      Store : F.Owner;
      Config : Settings.Config;
   begin
      D.Create_Directory (Temp);
      Assert (F.Write (Temp & "/nav.pdf", Data), "navigation sample");
      Assert (F.Write (Many_Path, Repeated), "repeated sample");
      Assert (F.Acquire (Store, Dir), "workflow writer");
      Config.Bindings (1 .. 9) := [Settings.Open_File, Settings.Search, Settings.Bookmark, Settings.Add_Note,
                          Settings.Highlight, Settings.Show_Marks, Settings.Export_JSON,
                          Settings.Export_MD, Settings.Information];
      Config.Bindings (10 .. 17) :=
        [Settings.Actual_Size, Settings.Zoom_Percent, Settings.Toggle_Cover, Settings.Show_Results,
         Settings.Show_Outline, Settings.Show_Annotations, Settings.Show_Local, Settings.Show_Thumbnails];
      Assert (Settings.Save (Store, Config), "workflow keys");
   end Sample;
begin
   Messages.Runtime.Initialize (Catalog, Hostkit.Resources.Beside_Executable ("share/catalogs/pdf_viewer.catalog"));
   Sample;
   Files.Append (Root & "tests/fixtures/basic.pdf");
   Files.Append (Temp & "/nav.pdf");
   Files.Append (Root & "tests/fixtures/mixed.pdf");
   Files.Append (Many_Path);
   Press (K.F, True);
   Type_Value ("x");
   Press (K.Enter);
   Alt (K.D);
   Press (K.Down, Expected => "show_results");
   Plan.Append (Step'(Name => To_Unbounded_String ("@result"), others => <>));
   Press (K.Enter);
   Press (K.Up);
   Click (44, 115);
   Press (K.B);
   Press (K.F3);
   Press (K.F3, Shift => True);
   Press (K.F3, Shift => True);
   Press (K.Escape);
   Press (K.Tab, True, True);
   Press (K.Key_End);
   Press (K.Page_Up, Page => 4);
   Press (K.Left, Page => 3);
   Press (K.Right);
   Press (K.Up);
   Press (K.Down);
   Press (K.Home);
   Alt (K.A);
   Alt (K.B);
   Type_Value ("999");
   Press (K.Enter);
   Press (K.A, True, Expected => "zoom_hint");
   Type_Value ("133");
   Press (K.Enter);
   Press (K.Z, True, Expected => "133%");
   Press (K.Up);
   Press (K.Down);
   Press (K.Enter);
   Press (K.Key_0, True, True, Expected => "125%");
   Press (K.M, Expected => "100%");
   Press (K.M, True);
   Click (600, 300);
   Click (700, 300);
   Press (K.Escape, Expected => "distance");
   Press (K.M, True, Expected => "measure_off");
   Press (K.Escape, Expected => "measure_hint");
   Alt (K.C);
   Press (K.Page_Down);
   Press (K.Page_Up, Page => 3);
   Press (K.L, True, Page => 1);
   Press (K.Page_Down);
   Press (K.Page_Up, Page => 2);
   Press (K.M);
   Press (K.M);
   Alt (K.H);
   Press (K.B, Expected => "thumbnails");
   Press (K.Page_Down, Shift => True);
   Press (K.Page_Up, Shift => True, Page => 2);
   Press (K.Escape, Page => 1);
   Press (K.G, True);
   Type_Value ("99");
   Press (K.Backspace);
   Press (K.Enter);
   Press (K.G, True, Expected => "bad_page");
   Press (K.Escape);
   Press (K.B);
   Click (40, 250);
   Press (K.B, Page => 2);
   Press (K.M);
   Press (K.M);
   Pointer (Wheel, 0, -14);
   Pointer (Wheel, 0, 14);
   Press (K.M);
   Click (170, 16);
   Press (K.F4);
   Press (K.Down);
   Press (K.Enter);
   Press (K.Up, Page => 2);
   Press (K.Enter);
   Click (60, 180);
   Click (65, 205);
   Press (K.Enter, Expected => "external");
   Press (K.Escape, Expected => "external");
   Press (K.I, True);
   Press (K.Escape, Expected => "inert");
   Click (64, 230);
   Click (64, 260);
   Click (64, 288);
   Click (64, 314);
   Alt (K.E);
   Press (K.Down, Expected => "outline");
   Press (K.Enter);
   Press (K.Up, Page => 2);
   Press (K.Enter);
   Alt (K.F);
   Press (K.Enter, Expected => "show_annotations");
   Click (60, 85);
   Pointer (Down, 200, 125);
   Pointer (Move, 231, 125);
   Pointer (Up, 231, 125);
   Press (K.B);
   Click (45, 16);
   Click (190, 248);
   Pointer (Down, 1, 200, True);
   Pointer (Up, 1, 200);
   Pointer (Down, 164, 242, True);
   Pointer (Move, 164, 740);
   Pointer (Up, 164, 740);
   Press (K.Key_0, True);
   Pointer (Down, 160, 240, True);
   Pointer (Move, 354, 240);
   Pointer (Up, 354, 240);
   Press (K.Right, Shift => True);
   Press (K.Left, Shift => True);
   Press (K.A, True);
   Press (K.H, True);
   Press (K.Key_5, True);
   Press (K.Key_3, True);
   Press (K.Key_4, True);
   Type_Value ("ab");
   Press (K.Home);
   Press (K.Right, Shift => True);
   Press (K.X, True);
   Press (K.V, True);
   Press (K.Key_End);
   Press (K.Left, Shift => True);
   Press (K.C, True);
   Press (K.Delete);
   Press (K.V, True);
   Press (K.Backspace);
   Press (K.Enter);
   Alt (K.G);
   Press (K.Down, Expected => "browse_marks");
   Press (K.Enter);
   Press (K.B);
   Press (K.Key_6, True);
   Press (K.Down);
   Press (K.C);
   Press (K.C, Expected => "mark_green");
   Press (K.E, Expected => "mark_blue");
   Type_Value ("erase this");
   Press (K.Enter);
   Press (K.B, True);
   Press (K.Down);
   Press (K.E);
   Press (K.A, True);
   Press (K.Backspace);
   Press (K.Enter);
   Press (K.B, True);
   Press (K.Enter);
   Press (K.B, True);
   Press (K.Delete);
   Press (K.Enter);
   Press (K.Key_7, True);
   Type_Value (Target);
   Press (K.Enter);
   Press (K.Key_7, True, Expected => "exported");
   Type_Value (Target);
   Press (K.Enter);
   Press (K.Enter, Expected => "overwrite");
   Press (K.Key_8, True);
   Press (K.Escape);
   Press (K.Key_2, True);
   Press (K.F2);
   Press (K.F3);
   Press (K.F4);
   Type_Value ("NotHere!");
   Press (K.Backspace);
   Press (K.Enter);
   Press (K.Escape, Expected => "no_matches");
   --  The bound Information action opens the information pane beside the page, and Esc closes it. The pane narrows
   --  the page, so its new place is unsaved for a moment: this comes after the search, whose notice that would hide.
   Press (K.Key_9, True);
   Press (K.Escape, Expected => "info_size");
   Press (K.Key_1, True);
   Press (K.Down);
   Press (K.Up);
   Press (K.Enter);
   Press (K.Escape);
   Press (K.F1);
   Press (K.Up);
   Press (K.Down);
   Press (K.Escape);
   Click (15, 52);
   Click_Row;
   Press (K.Escape);
   Press (K.Minus, True);
   Press (K.R, True, True);
   Press (K.F11);
   Press (K.F1);
   Press (K.Enter);
   Click_Row;
   Press (K.Escape);
   Menu ("recent_files");
   Press (K.Delete, Expected => "recent_hint");
   Press (K.Enter, Expected => "delete_hint");
   Menu ("recent_files");
   Press (K.Enter);
   Menu ("clear_recent");
   Press (K.Enter);
   Menu ("reset_marks");
   Press (K.Enter);
   Menu ("forget_state");
   Press (K.Enter);
   Press (K.Tab, True, True);
   Press (K.W, True);
   Assert (Show (Files, Text'Access, True, False, Observe'Access, Dir, Observe_Tree => Capture'Access)
           and then Index > Plan.Last_Index, "workflow step" & Index'Image);
   declare
      JSON : Jsonlib.Documents.Document;
      Error : Jsonlib.Errors.Error_Info;
      First : Jsonlib.Documents.Node;
   begin
      Jsonlib.Parsers.Parse (To_String (F.Read (Target)), JSON, Error);
      Assert (not Jsonlib.Errors.Failed (Error), "UI export");
      First := JSON.Element (JSON.Member (JSON.Root, "marks"), 1);
      Assert (JSON.As_Integer (JSON.Member (First, "color")) = 2
              and then JSON.As_String (JSON.Member (First, "note")) = "", "edited mark export");
   end;
   D.Delete_Tree (Temp);
exception
   when others =>  --  AQ: audited exception boundary. Remove temporary workflow files and propagate.
      if D.Exists (Temp) then
         D.Delete_Tree (Temp);
      end if;
      raise;
end Workflow_Checks;
