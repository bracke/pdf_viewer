separate (Desktop_Checks)
procedure Search_Form_Check is
   use type Guikit.Draw.Accessibility_Role;
   use Ada.Strings.Unbounded;
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage : Natural := 0;
   Chip : Guikit.Draw.Accessibility_Node;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   function Has (Role : Guikit.Draw.Accessibility_Role; Name : String) return Boolean is
     (for some N of Tree => N.Role = Role and then To_String (N.Name) = Name);
   function Find (Role : Guikit.Draw.Accessibility_Role; Name : String) return Guikit.Draw.Accessibility_Node is
   begin
      for N of Tree loop
         if N.Role = Role and then To_String (N.Name) = Name then
            return N;
         end if;
      end loop;
      raise Program_Error with "no node " & Name & Stage'Image;
   end Find;
   function At_Chip (Pointer : Viewer_Desktop.Pointer_Action) return Viewer_Desktop.Input is
     (Pointer => Pointer, X => Chip.X + Chip.Width / 2, Y => Chip.Y + Chip.Height / 2, others => <>);
   --  Ctrl+F shows the search as Files' filter field: a field to type in, and a chip per option, lit while on.
   --  A click on the literal chip turns it on, F3 the whole-words one, what is typed goes into the field, and Esc
   --  closes the form.
   procedure Inspect (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input) is
      pragma Unreferenced (Page, Quads, Ink);
      Field : constant String := Text ("find_text");
   begin
      Index := Index + 1;
      Assert (Index < 2_000, "bounded search form" & Stage'Image);
      case Stage is
         when 0 =>
            if Active.Pages > 0 then
               Stage := 1;
               Send := (Key => K.F, Primary => True, others => <>);
            end if;
         when 1 =>
            Assert (Find (Guikit.Draw.Role_Text_Input, Field).Focused, "search field focused");
            --  Hidden text is searched unless turned off; the other options are off.
            for Key of Option_Keys loop
               Assert (Find (Guikit.Draw.Role_Button, Text (Key.all)).Selected = (Key.all = "invisible"),
                       "chip state " & Key.all);
            end loop;
            Chip := Find (Guikit.Draw.Role_Button, Text ("literal"));
            Assert (Chip.Y = Find (Guikit.Draw.Role_Text_Input, Field).Y - 5, "chip beside the field");
            Stage := 2;
            Send := At_Chip (Viewer_Desktop.Down);
         when 2 =>
            Stage := 3;
            Send := At_Chip (Viewer_Desktop.Up);
         when 3 =>
            Assert (Find (Guikit.Draw.Role_Button, Text ("literal")).Selected, "literal chip on");
            Assert (not Find (Guikit.Draw.Role_Button, Text ("words")).Selected, "words chip still off");
            Stage := 4;
            Send := (Key => K.F3, others => <>);
         when 4 =>
            Assert (Find (Guikit.Draw.Role_Button, Text ("words")).Selected, "F3 turns on the words chip");
            Stage := 5;
            Send := (Character_Input => 'q', others => <>);
         when 5 =>
            Assert (To_String (Find (Guikit.Draw.Role_Text_Input, Field).Description) = "q", "typed into the field");
            Stage := 6;
            Send := (Key => K.Escape, others => <>);
         when 6 =>
            Assert (not Has (Guikit.Draw.Role_Text_Input, Field), "Esc closes the search");
            Stage := 7;
            Send.Stop := True;
         when others =>
            null;
      end case;
   end Inspect;
begin
   Inputs.Append (Root & "tests/fixtures/basic.pdf");
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Observe_Tree => Capture'Access)
           and then Stage = 7, "search form" & Stage'Image);
end Search_Form_Check;
