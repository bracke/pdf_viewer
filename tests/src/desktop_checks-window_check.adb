separate (Desktop_Checks)
procedure Window_Check is
   Inputs : Viewer_Chooser.Paths.Vector;
   Index, Stage, Open, Focused : Natural := 0;
   Mixed : Session_Id := 0;
   procedure Count (Windows, Focus : Natural) is
   begin
      Open := Windows;
      Focused := Focus;
   end Count;
   --  Ctrl+Shift+N opens a window, Ctrl+Shift+W closes one.
   function Window_Key (Key : K.Key; Window : Natural := 0) return Viewer_Desktop.Input is
     (Key => Key, Primary => True, Shift => True, Window => Window, others => <>);
   --  Move a tab out by dragging it below the tab bar.
   procedure First_Steps (Active : Snapshot; Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 0 =>
            --  Both files open in the first window, the second one shown.
            if Active.Pages > 0 then
               Assert (Open = 1 and then Focused = 1, "one window at first" & Open'Image);
               Mixed := Active.Version.Id;
               Stage := 1;
               Send := (Pointer => Viewer_Desktop.Down, X => 200, Y => 16, others => <>);
            end if;
         when 1 =>
            --  Let go of the second tab well below the tab bar: it gets a window of its own.
            Stage := 2;
            Send := (Pointer => Viewer_Desktop.Up, X => 300, Y => 600, others => <>);
         when 2 =>
            if Open = 2 then
               Assert (Focused = 2 and then Active.Version.Id = Mixed, "the tab moved into a new window");
               Stage := 3;
               Send := Window_Key (K.N);
            end if;
         when others =>
            null;
      end case;
   end First_Steps;
   --  Open an empty window and show a file that is open in another window.
   procedure Open_Steps (Active : Snapshot; Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 3 =>
            if Open = 3 then
               Assert (Focused = 3 and then Active.Version.Id = 0, "a new window is empty");
               Stage := 4;
               Send.Drop_Path := Ada.Strings.Unbounded.To_Unbounded_String (Root & "tests/fixtures/basic.pdf");
            end if;
         when 4 =>
            --  The file is open in the first window, which takes the keyboard.
            if Focused = 1 then
               Assert (Open = 3 and then Active.Pages > 0 and then Active.Version.Id /= Mixed,
                       "an open file is shown in its window" & Open'Image);
               Stage := 5;
               Send := Window_Key (K.W, Window => 3);
            end if;
         when others =>
            null;
      end case;
   end Open_Steps;
   --  Close a window and move a tab into another.
   procedure Later_Steps (Active : Snapshot; Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 5 =>
            if Open = 2 then
               Stage := 6;
               Send := (Pointer => Viewer_Desktop.Down, X => 20, Y => 16, Window => 1, others => <>);
            end if;
         when 6 =>
            --  Let go over the second window: the tab joins it.
            Stage := 7;
            Send := (Pointer => Viewer_Desktop.Up, X => 1200, Y => 300, others => <>);
         when 7 =>
            if Focused = 2 and then Active.Pages > 0 and then Active.Version.Id /= Mixed then
               Stage := 8;
               Send := Window_Key (K.W, Window => 1);
            end if;
         when others =>
            null;
      end case;
   end Later_Steps;
   --  Close the window left empty and open windows up to the limit.
   procedure Last_Steps (Active : Snapshot; Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 8 =>
            if Open = 1 then
               Assert (Focused = 2 and then Active.Pages > 0, "closing a window leaves the others");
               Stage := 9;
               Send := Window_Key (K.N);
            end if;
         when 9 | 10 | 11 =>
            if Open = Stage - 7 then
               Stage := Stage + 1;
               Send := Window_Key (K.N);
            end if;
         when 12 =>
            Assert (Open = 4, "at most four windows" & Open'Image);
            Stage := 13;
            Send.Stop := True;
         when others =>
            null;
      end case;
   end Last_Steps;
   procedure Inspect_Windows
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded windows" & Stage'Image);
      if Stage <= 2 then
         First_Steps (Active, Send);
      elsif Stage <= 4 then
         Open_Steps (Active, Send);
      elsif Stage <= 7 then
         Later_Steps (Active, Send);
      else
         Last_Steps (Active, Send);
      end if;
   end Inspect_Windows;
begin
   Inputs.Append (Root & "tests/fixtures/basic.pdf");
   Inputs.Append (Root & "tests/fixtures/mixed.pdf");
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Windows'Access,
                                Observe_Windows => Count'Access) and then Stage = 13,
           "separate windows" & Stage'Image);
end Window_Check;
