with Viewer_Settings;
with Viewer_Icons;
with Ada.Directories;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with AUnit.Assertions; use AUnit.Assertions;
with Viewer_Sessions;
with Viewer_Chooser;
with Viewer_Desktop;
with Glfw.Input.Keys;
with Guikit.Accessibility;
with Guikit.Draw; use Guikit.Draw;
with Messages.Arguments;
with Messages.Result;
with Messages.Runtime;
with Hostkit.Resources;

procedure Access_Checks is
   package K renames Glfw.Input.Keys;
   use type Messages.Result.Render_Status;
   Root : constant String := (if Ada.Directories.Exists ("share/fonts") then "" else "../");
   Path : constant String := Hostkit.Resources.Beside_Executable ("share/catalogs/pdf_viewer.catalog");
   Catalog : Messages.Runtime.Instance;
   Locale : Unbounded_String := To_Unbounded_String ("en");
   Files : Viewer_Chooser.Paths.Vector;
   Tree : Accessibility_Node_Vectors.Vector;
   Step : Natural := 0;
   Presses : Natural := 0;
   function Lookup (Lang, Key : String) return String is
      Args : Messages.Arguments.Arguments;
      V : constant Messages.Result.Render_Result := Messages.Runtime.Render (Catalog, Lang, Key, Args);
   begin
      Assert (V.Status = Messages.Result.Success, "missing " & Lang & "." & Key);
      return Messages.Result.Output_Text (V.Text);
   end Lookup;
   function Text (Key : String) return String is (Lookup (To_String (Locale), Key));
   procedure Language (Code : String) is
   begin
      Locale := To_Unbounded_String (if Code = "" then "en" else Code);
   end Language;
   procedure Check_Catalog is
      F : Ada.Text_IO.File_Type;
      Lines : Unbounded_String;
      type Code_List is array (Positive range <>) of String (1 .. 2);
      --  The languages Files translates in full, the right-to-left ones last.
      Languages : constant Code_List :=
        ["en", "de", "da", "fr", "es", "sv", "nb", "nl", "it", "pt", "fi", "ar", "he", "fa", "ur", "yi"];
      Keys : Viewer_Chooser.Paths.Vector;
   begin
      Ada.Text_IO.Open (F, Ada.Text_IO.In_File, Path);
      while not Ada.Text_IO.End_Of_File (F) loop
         declare
            L : constant String := Ada.Text_IO.Get_Line (F);
            Stop : constant Natural := Ada.Strings.Fixed.Index (L, " = ");
         begin
            if Stop > 4 and then L (3) = '.' and then (for some Code of Languages => L (1 .. 2) = Code) then
               Append (Lines, ASCII.LF & L);
               if L (1 .. 3) = "en." then
                  Keys.Append (L (4 .. Stop - 1));
               end if;
            end if;
         end;
      end loop;
      Ada.Text_IO.Close (F);
      Assert (Keys.Last_Index >= 177, "catalog size");
      for Key of Keys loop
         for Code of Languages loop
            Assert (Count (Lines, ASCII.LF & Code & "." & Key & " = ") = 1, "key coverage " & Code & "." & Key);
            Assert (Lookup (Code, Key)'Length > 0, "catalog text " & Code & "." & Key);
         end loop;
      end loop;
   end Check_Catalog;
   --  Every icon the toolbar draws is shipped and well formed, and an icon is fitted to the square it is drawn in.
   procedure Check_Icons is
      type Name is access constant String;
      type Name_List is array (Positive range <>) of Name;
      Names : constant Name_List :=
        [new String'("menu"), new String'("open"), new String'("save"), new String'("back"), new String'("forward"),
         new String'("previous-page"), new String'("next-page"), new String'("go-to"), new String'("zoom-out"),
         new String'("zoom-in"), new String'("fit-page"), new String'("fit-width"), new String'("rotate-left"),
         new String'("rotate-right"), new String'("single"), new String'("spread"), new String'("continuous"),
         new String'("continuous-spread"), new String'("search"), new String'("info"), new String'("sidebar"),
         new String'("overview"),
         new String'("focus"), new String'("full-screen"), new String'("repair"), new String'("close")];
      Shapes : Triangle_Command_Vectors.Vector;
   begin
      for Icon of Names loop
         Assert (Viewer_Icons.Shape (Icon.all).Valid, "toolbar icon " & Icon.all);
      end loop;
      --  The minus is one bar, 12 .. 52 across and 29 .. 35 down a 64-unit grid: drawn at 100, 10 in 32 pixels
      --  it spans 106 .. 126 and 24.5 .. 27.5.
      Viewer_Icons.Draw (Shapes, Viewer_Icons.Shape ("zoom-out"), 100, 10, 32, Text_Color);
      Assert (Natural (Shapes.Length) = 2 and then Shapes (1).X1 = 106.0 and then Shapes (1).Y1 = 24.5
              and then Shapes (1).X3 = 126.0 and then Shapes (1).Y3 = 27.5, "icon fitted to its square");
      Assert (not Viewer_Icons.Shape ("absent").Valid, "missing icon");
      Viewer_Icons.Draw (Shapes, Viewer_Icons.Shape ("absent"), 0, 0, 32, Text_Color);
      Assert (Natural (Shapes.Length) = 2, "missing icon draws nothing");
   end Check_Icons;
   procedure Capture (Nodes : Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   function Node (Role : Accessibility_Role; Name : String := "") return Positive is
   begin
      for I in 1 .. Tree.Last_Index loop
         if Tree (I).Role = Role and then (Name = "" or else Tree (I).Name = Name) then
            return I;
         end if;
      end loop;
      raise Program_Error with Role'Image & Step'Image;
   end Node;
   function Has (Role : Accessibility_Role) return Boolean is (for some N of Tree => N.Role = Role);
   procedure Inspect
     (Active : Viewer_Sessions.Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Ink);
      --  The information pane beside the page, as Files' own, naming the document's size; and after Esc, none.
      procedure Check_Pane is
         Pane : constant Positive := Node (Role_Pane, Text ("info_pane"));
      begin
         Assert (Quads > 0 and then Tree (Pane).X > 0 and then Has (Role_Document), "information pane beside the page");
         Assert (Tree (Node (Role_Button, Text ("show_info"))).Selected, "information button pressed");
         Assert (Tree (Node (Role_Static_Text, Text ("info_size"))).X > Tree (Pane).X, "information pane fields");
      end Check_Pane;
      procedure Check_Closed is
      begin
         if Step = 5 and then Presses = 0 then
            Assert (not Has (Role_Pane), "Esc closes the information pane");
         end if;
      end Check_Closed;
      procedure Read_Page is
      begin
         case Step is
            when 1 =>
               Assert (Tree (Node (Role_Tab, "basic.pdf")).Selected, "active tab in overflow strip");
               Assert (not Tree (Node (Role_Button, Text ("toggle_sidebar"))).Selected, "sidebar button released");
               Assert (Index (Tree (Node (Role_Document)).Description, "Reader") /= 0, "reading text");
               Send.Select_Node := Node (Role_Document);
            when 2 =>
               Assert (Tree (Node (Role_Static_Text, Text ("selected_text"))).Selected, "exposed selection");
               Send.Activate := Node (Role_Link);
            when 3 => Send.Activate := Node (Role_Button, Text ("show_info"));
            when 4 =>
               Check_Pane;
               Send.Key := K.Escape;
            when 5 .. 8 =>
               Check_Closed;
               --  F8 steps through every language; Arabic, the right-to-left one, comes last.
               Send.Key := K.F8;
               Presses := Presses + 1;
               if Step = 8 and then Presses < Viewer_Settings.Language'Pos (Viewer_Settings.Language'Last) then
                  Step := 7;
               end if;
            when 9 =>
               Assert (Locale = "ar" and then Tree (Node (Role_Button, Text ("commands"))).X > 512
                       and then Quads > 0, "RTL toolbar with document");
               Send.Key := K.F7;
            when 10 => Send.Key := K.F7;
            when others => raise Program_Error;
         end case;
      end Read_Page;

      procedure Edit_Shortcuts is
      begin
         case Step is
            when 11 => Send.Key := K.F9;
            when 12 => Send.Key := K.Right;
            when 13 => Send.Key := K.Down;
            when 14 => Send.Key := K.Right;
            when 15 => Send.Key := K.Enter;
            when 16 =>
               Assert (Quads = 0 and then Tree (Node (Role_Status, Text ("duplicate_key"))).Enabled,
                       "conflict detected");
               Send.Key := K.Right;
            when 17 => Send.Key := K.Enter;
            when 18 =>
               Send.Key := K.Key_2;
               Send.Primary := True;
            when 19 =>
               Assert (Tree (Node (Role_Text_Input)).Focused, "shortcut search");
               Send.Key := K.Escape;
            when 20 =>
               Assert (Tree (Node (Role_Document)).Focused, "restored focus");
               Send.Key := K.F1;
            when others => raise Program_Error;
         end case;
      end Edit_Shortcuts;

      procedure Navigate_Lists is
      begin
         case Step is
            when 21 => Send.Focus_Node := Node (Role_Menu_Item);
            when 22 =>
               Assert (Tree (Node (Role_Menu_Item)).Focused, "menu focus request");
               Send.Key := K.Escape;
            when 23 => Send.Key := K.B;
            when 24 =>
               Assert (Tree (Node (Role_Button, Text ("toggle_sidebar"))).Selected, "sidebar button pressed");
               Send.Activate := Node (Role_List_Item);
            when 25 => Send.Key := K.F4;
            when 26 => Send.Select_Node := Node (Role_List_Item);
            when 27 => Send.Key := K.F9;
            when 28 => Send.Select_Node := Node (Role_List_Item);
            when 29 => Send.Key := K.Down;
            when 30 => Send.Key := K.Delete;
            when others => raise Program_Error;
         end case;
      end Navigate_Lists;

      procedure Test_Reassignment is
      begin
         case Step is
            when 31 .. 38 => Send.Key := K.Down;
            when 39 .. 40 => Send.Key := K.Right;
            when 41 => Send.Key := K.Enter;
            when 42 =>
               Send.Key := K.A;
               Send.Alt := True;
            when 43 =>
               Assert (Tree (Node (Role_Text_Input)).Focused, "reassigned Alt+A");
               Send.Character_Input := 'a';
            when 44 =>
               Assert (Tree (Node (Role_Text_Input)).Description = "a", "accessible field content");
               Send.Key := K.Escape;
            when 45 => Send.Activate := Node (Role_Tab);
            when 46 =>
               Assert (Tree (Node (Role_Tab_List)).Enabled, "tab action");
               Send.Key := K.Tab;
               Send.Primary := True;
               Send.Shift := True;
            when 47 =>
               Send.Stop := True;
            when others => raise Program_Error;
         end case;
      end Test_Reassignment;

   begin
      Step := Step + 1;
      Send := (others => <>);
      Assert (Guikit.Accessibility.Tree_Of (Tree).Focused > 0, "focused tree");
      case Step is
         when 1 .. 10 => Read_Page;
         when 11 .. 20 => Edit_Shortcuts;
         when 21 .. 30 => Navigate_Lists;
         when 31 .. 47 => Test_Reassignment;
         when others => raise Program_Error;
      end case;
   end Inspect;
begin
   Messages.Runtime.Initialize (Catalog, Path);
   Check_Catalog;
   Check_Icons;
   for I in 1 .. 8 loop
      Files.Append (Root & "tests/fixtures/absent-" & I'Image & ".pdf");
   end loop;
   Files.Append (Root & "tests/fixtures/basic.pdf");
   Assert (Viewer_Desktop.Show (Files, Text'Access, True, False, Inspect'Access, Set_Locale => Language'Access,
                                Observe_Tree => Capture'Access) and then Step = 47, "access workflow" & Step'Image);
end Access_Checks;
