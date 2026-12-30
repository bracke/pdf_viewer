separate (Desktop_Checks)
procedure Settings_Check is
   use type Guikit.Draw.Theme_Kind, Viewer_Settings.Action;
   use type Ada.Strings.Unbounded.Unbounded_String;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/settings-" & Viewer_Files.Random_ID;
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage : Natural := 0;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   --  Whether a node names Name, or describes itself with it, as guikit's choice buttons do with their row's label.
   function Shows (Name : String) return Boolean is
     (for some N of Tree => N.Name = Ada.Strings.Unbounded.To_Unbounded_String (Name)
        or else N.Description = Ada.Strings.Unbounded.To_Unbounded_String (Name));
   --  The first node in the given role.
   function First (Role : Guikit.Draw.Accessibility_Role) return Guikit.Draw.Accessibility_Node is
   begin
      for N of Tree loop
         if Guikit.Draw."=" (N.Role, Role) then
            return N;
         end if;
      end loop;
      raise Program_Error with "no node in role " & Role'Image;
   end First;
   --  Whether the settings are in a window of their own, Files' 760 pixels wide, which the pane fills.
   function Own_Window return Boolean is
      Window : constant Guikit.Draw.Accessibility_Node := First (Guikit.Draw.Role_Window);
   begin
      if Window.Name /= Text ("show_settings") or else Window.Width /= 760 then
         return False;
      end if;
      for N of Tree loop
         if Guikit.Draw."=" (N.Role, Guikit.Draw.Role_Dialog) and then N.Name = Text ("show_settings") then
            return N.X = 0 and then N.Width = Window.Width;
         end if;
      end loop;
      return False;
   end Own_Window;
   function Key (Code : K.Key; Primary : Boolean := False) return Viewer_Desktop.Input is
     (Key => Code, Primary => Primary, others => <>);
   --  Ctrl+Comma opens the panel; Right turns the theme to light; Down to dark pages, Space turns them on.
   procedure Appearance_Steps (Active : Snapshot; Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 0 =>
            if Active.Pages > 0 then
               Stage := 1;
               Send := Key (K.Comma, True);
            end if;
         when 1 =>
            Assert (Shows (Text ("show_settings")) and then Shows (Text ("settings_theme")), "settings panel shown");
            Assert (Own_Window, "settings in a window of their own");
            Stage := 2;
            Send := Key (K.Right);
         when 2 .. 4 =>
            Stage := Stage + 1;
            Send := Key (K.Down);
         when 5 =>
            Stage := 6;
            Send := Key (K.Space);
         when others =>
            Stage := 7;
            Send := (Key => K.Tab, Primary => True, others => <>);
      end case;
   end Appearance_Steps;
   --  Ctrl+Tab went to Reading: Down twice to the seconds per page, Right adds one; Down to the source editor,
   --  typed text goes in; Escape closes the settings window.
   procedure Reading_Steps (Send : in out Viewer_Desktop.Input) is
      Typed : constant Wide_Wide_String := "ed %l";
   begin
      case Stage is
         when 7 =>
            Assert (Shows (Text ("toggle_reload")), "the Reading section");
            Stage := 8;
            Send := Key (K.Down);
         when 8 | 10 =>
            Stage := Stage + 1;
            Send := Key (K.Down);
         when 9 =>
            Stage := 10;
            Send := Key (K.Right);
         when 11 .. 15 =>
            Send.Character_Input := Typed (Typed'First + Stage - 11);
            Stage := Stage + 1;
         when 16 =>
            Stage := 17;
            Send := Key (K.Escape);
         when others =>
            Assert (not Shows (Text ("settings_theme")) and then First (Guikit.Draw.Role_Window).Name = Text ("title"),
                    "Escape closes the settings window, and the document's window has the keyboard");
            Stage := 30;
            Send := Key (K.F1);
      end case;
   end Reading_Steps;
   function Menu_Items return Natural is
      Count : Natural := 0;
   begin
      for N of Tree loop
         if Guikit.Draw."=" (N.Role, Guikit.Draw.Role_Menu_Item) then
            Count := Count + 1;
         end if;
      end loop;
      return Count;
   end Menu_Items;
   --  F1 opens the command palette as Files shows its own: centred near the top over the window, with a search
   --  field and a description under each command; typing "theme" leaves the commands that match, Change theme
   --  among them with its description; Escape closes it.
   procedure Palette_Steps (Send : in out Viewer_Desktop.Input) is
      Typed : constant Wide_Wide_String := "theme";
      Window : constant Guikit.Draw.Accessibility_Node := First (Guikit.Draw.Role_Window);
   begin
      case Stage is
         when 30 =>
            Assert ((for some N of Tree => Guikit.Draw."=" (N.Role, Guikit.Draw.Role_Dialog)
                       and then N.Name = Text ("commands") and then abs (N.X + N.Width / 2 - Window.Width / 2) <= 1
                       and then N.Y < 72 and then N.Width >= Window.Width * 3 / 4),
                    "command palette centred near the top, as in Files");
            Assert ((for some N of Tree => Guikit.Draw."=" (N.Role, Guikit.Draw.Role_Text_Input)),
                    "command palette search field");
            Assert ((for some N of Tree => Guikit.Draw."=" (N.Role, Guikit.Draw.Role_Menu_Item) and then N.Focused
                       and then N.Selected), "the highlighted command focused");
            Assert (Menu_Items > 5, "every command listed");
            Assert (Shows (Text ("choose_desc")), "each command described, as in Files");
            Send.Character_Input := Typed (Typed'First);
            Stage := 31;
         when 31 .. 34 =>
            Send.Character_Input := Typed (Typed'First + Stage - 30);
            Stage := Stage + 1;
         when 35 =>
            Assert (Shows (Text ("change_theme")) and then Menu_Items in 1 .. 5, "typing finds Change theme"
                    & Menu_Items'Image);
            Assert (Shows (Text ("change_theme_desc")), "Change theme described");
            Stage := 36;
            Send := Key (K.Escape);
         when others =>
            Assert (Menu_Items = 0, "command palette closed");
            Stage := 18;
            Send.Stop := True;
      end case;
   end Palette_Steps;
   procedure Inspect_Change
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 2_000, "bounded settings" & Stage'Image);
      if Stage < 7 then
         Appearance_Steps (Active, Send);
      elsif Stage < 18 then
         Reading_Steps (Send);
      elsif Stage >= 30 then
         Palette_Steps (Send);
      end if;
   end Inspect_Change;
   --  Ctrl+1, bound to Reset settings, puts them back.
   procedure Inspect_Reset
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 2_000, "bounded reset" & Stage'Image);
      if Stage = 18 and then Active.Pages > 0 then
         Stage := 19;
         Send := Key (K.Key_1, True);
      elsif Stage = 19 then
         Stage := 20;
         Send.Stop := True;
      end if;
   end Inspect_Reset;
   function Loaded return Viewer_Settings.Config is
      Store : Viewer_Files.Owner;
      Result : Viewer_Settings.Config;
   begin
      Assert (Viewer_Files.Acquire (Store, Folder & "/state") and then Viewer_Settings.Load (Store, Result),
              "settings load");
      return Result;
   end Loaded;
begin
   Ada.Directories.Create_Directory (Folder);
   Inputs.Append (Root & "tests/fixtures/basic.pdf");
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Change'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 18,
           "settings changed" & Stage'Image);
   declare
      Changed : Viewer_Settings.Config := Loaded;
      Store : Viewer_Files.Owner;
   begin
      Assert (Changed.Theme = Guikit.Draw.Theme_Light, "theme saved");
      Assert (Changed.Dark_Pages, "dark pages saved");
      Assert (Changed.Advance_Seconds = 11, "seconds per page saved" & Changed.Advance_Seconds'Image);
      Assert (Ada.Strings.Unbounded.To_String (Changed.Source_Editor) = "ed %l",
              "source editor saved: " & Ada.Strings.Unbounded.To_String (Changed.Source_Editor));
      Changed.Bindings (1) := Viewer_Settings.Reset_Settings;
      Assert (Viewer_Files.Acquire (Store, Folder & "/state") and then Viewer_Settings.Save (Store, Changed),
              "reset key bound");
   end;
   Index := 0;
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Reset'Access, Folder & "/state")
           and then Stage = 20, "settings reset" & Stage'Image);
   declare
      Reset : constant Viewer_Settings.Config := Loaded;
   begin
      Assert (Reset.Theme = Guikit.Draw.Theme_Dark and then not Reset.Dark_Pages and then Reset.Advance_Seconds = 10
              and then Ada.Strings.Unbounded.Length (Reset.Source_Editor) = 0, "defaults back");
      Assert (Reset.Bindings (1) = Viewer_Settings.Reset_Settings, "shortcuts kept");
   end;
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Settings_Check;
