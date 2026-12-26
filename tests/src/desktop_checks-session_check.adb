with Ada.Strings.Fixed;

separate (Desktop_Checks)
procedure Session_Check is
   Folder : constant String := Ada.Directories.Full_Name (".") & "/session-" & Viewer_Files.Random_ID;
   Inputs, None : Viewer_Chooser.Paths.Vector;
   Index, Stage, Open, Focused : Natural := 0;
   procedure Count (Windows, Focus : Natural) is
   begin
      Open := Windows;
      Focused := Focus;
   end Count;
   Mixed : Session_Id := 0;
   function Press (Pointer : Viewer_Desktop.Pointer_Action; X, Y : Integer) return Viewer_Desktop.Input is
     (Pointer => Pointer, X => X, Y => Y, others => <>);
   --  Move the shown tab first with Ctrl+Shift+Page Up, then drag the other tab back in front of it.
   procedure Order_Steps (Active : Snapshot; Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 0 =>
            if Active.Pages > 0 then
               Mixed := Active.Version.Id;
               Stage := 1;
               Send := (Key => K.Page_Up, Primary => True, Shift => True, others => <>);
            end if;
         when 1 =>
            Stage := 2;
            Send := Press (Viewer_Desktop.Down, 20, 55);
         when 2 =>
            Assert (Active.Version.Id = Mixed, "the shown tab moved to the front");
            Stage := 3;
            Send := Press (Viewer_Desktop.Up, 20, 55);
         when 3 =>
            Stage := 4;
            Send := Press (Viewer_Desktop.Down, 200, 55);
         when 4 =>
            Assert (Active.Version.Id /= Mixed, "the other tab is second");
            Stage := 5;
            Send := Press (Viewer_Desktop.Up, 20, 55);
         when others =>
            null;
      end case;
   end Order_Steps;
   --  Drag the tab now second into a window of its own, then quit with both windows open.
   procedure Inspect_Quit
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 2_000, "bounded session quit" & Stage'Image);
      case Stage is
         when 0 .. 4 =>
            Order_Steps (Active, Send);
         when 5 =>
            Stage := 6;
            Send := Press (Viewer_Desktop.Down, 200, 55);
         when 6 =>
            Assert (Active.Version.Id = Mixed, "the dragged tab took the first place");
            Stage := 7;
            Send := Press (Viewer_Desktop.Up, 300, 600);
         when 7 =>
            if Open = 2 and then Active.Pages > 0 then
               Stage := 8;
               Send.Stop := True;
            end if;
         when others =>
            null;
      end case;
   end Inspect_Quit;
   --  Started without files, both windows come back, the one that had the keyboard first.
   procedure Inspect_Restore
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 2_000, "bounded session restore" & Stage'Image);
      if Stage = 8 and then Open = 2 and then Active.Pages > 0 then
         Assert (Focused = 1, "the first restored window has the keyboard");
         Stage := 9;
         Send.Stop := True;
      end if;
   end Inspect_Restore;
begin
   Ada.Directories.Create_Directory (Folder);
   Inputs.Append (Root & "tests/fixtures/basic.pdf");
   Inputs.Append (Root & "tests/fixtures/mixed.pdf");
   declare
      Shown : constant Boolean := Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Quit'Access,
                                                     Folder & "/state", Observe_Windows => Count'Access);
   begin
      Assert (Shown and then Stage = 8, "quit with two windows" & Stage'Image & Open'Image);
   end;
   declare
      Store : Viewer_Files.Owner;
      Loaded : Viewer_Settings.Config;
   begin
      Assert (Viewer_Files.Acquire (Store, Folder & "/state") and then Viewer_Settings.Load (Store, Loaded),
              "session settings load");
      Assert (Natural (Loaded.Session.Length) = 2, "two windows are kept" & Loaded.Session.Length'Image);
      Assert (Loaded.Session (1).Files.Last_Index = 1 and then Loaded.Session (2).Files.Last_Index = 1
              and then Ada.Strings.Fixed.Tail (Loaded.Session (1).Files (1), 9) = "mixed.pdf"
              and then Ada.Strings.Fixed.Tail (Loaded.Session (2).Files (1), 9) = "basic.pdf"
              and then Loaded.Session (1).Active = 1,
              "the windows' tabs are kept, the focused window first");
   end;
   Index := 0;
   Open := 0;
   Assert (Viewer_Desktop.Show (None, Text'Access, True, False, Inspect_Restore'Access, Folder & "/state",
                                Observe_Windows => Count'Access) and then Stage = 9,
           "the session comes back" & Stage'Image);
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Session_Check;
