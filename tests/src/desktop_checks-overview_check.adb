with Fixture_PDFs;
separate (Desktop_Checks)
procedure Overview_Check is
   use type Guikit.Draw.Accessibility_Role;
   use Ada.Strings.Unbounded;
   package F renames Viewer_Files;
   Path : constant String := Ada.Directories.Full_Name (".") & "/overview-" & F.Random_ID & ".pdf";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage : Natural := 0;
   Target : Guikit.Draw.Accessibility_Node;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   function Named (Role : Guikit.Draw.Accessibility_Role; Name : String) return Boolean is
     (for some N of Tree => N.Role = Role and then To_String (N.Name) = Name);
   function Item (Name : String) return Guikit.Draw.Accessibility_Node is
   begin
      for N of Tree loop
         if N.Role = Guikit.Draw.Role_List_Item and then To_String (N.Name) = Name then
            return N;
         end if;
      end loop;
      raise Program_Error with "no item " & Name & Stage'Image;
   end Item;
   --  The sidebar's first thumbnail: its list items are the pages' numbers.
   function First_Thumb return String is
   begin
      for N of Tree loop
         if N.Role = Guikit.Draw.Role_List_Item and then N.X < 200 then
            return To_String (N.Name);
         end if;
      end loop;
      return "";
   end First_Thumb;
   function Chosen return String is
   begin
      for N of Tree loop
         if N.Role = Guikit.Draw.Role_List_Item and then N.Selected then
            return To_String (N.Name);
         end if;
      end loop;
      return "";
   end Chosen;
   function Overview_Open return Boolean is (Named (Guikit.Draw.Role_List, Text ("show_overview")));
   function At_Item (Pointer : Viewer_Desktop.Pointer_Action) return Viewer_Desktop.Input is
     (Pointer => Pointer, X => Target.X + Target.Width / 2, Y => Target.Y + Target.Height / 2, others => <>);
   --  The wheel scrolls the sidebar's thumbnails and not the page; a click on one shows it and gives the column the
   --  arrows.
   procedure Sidebar_Steps (Active : Snapshot; Page : Natural; Send : out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 0 =>
            if Active.Pages = 12 then
               Stage := 1;
               Send := (Key => K.B, others => <>);
            end if;
         when 1 =>
            if First_Thumb = " 1" then
               Stage := 2;
               Send := (Pointer => Viewer_Desktop.Move, X => 100, Y => 300, others => <>);
            end if;
         when 2 =>
            Stage := 3;
            Send := (Pointer => Viewer_Desktop.Wheel, X => 0, Y => -1, others => <>);
         when 3 =>
            if First_Thumb = " 2" then
               Assert (Page = 1, "the wheel keeps the page" & Page'Image);
               Target := Item (" 3");
               Stage := 4;
               Send := At_Item (Viewer_Desktop.Down);
            end if;
         when 4 =>
            Stage := 5;
            Send := At_Item (Viewer_Desktop.Up);
         when others =>
            if Page = 3 then
               Stage := 6;
               Send := (Key => K.Down, others => <>);
            end if;
      end case;
   end Sidebar_Steps;
   --  A click in the overview shows its page and closes it.
   procedure Click_Steps (Page : Natural; Send : out Viewer_Desktop.Input);
   --  Ctrl+E opens the overview on the current page, arrows choose, Enter shows; a click there shows too.
   procedure Overview_Steps (Page : Natural; Send : out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 6 =>
            if Page = 4 then
               Stage := 7;
               Send := (Key => K.E, Primary => True, others => <>);
            end if;
         when 7 =>
            if Overview_Open then
               Assert (Chosen = Text ("page") & " 4", "the overview chooses the page shown: " & Chosen);
               Stage := 8;
               Send := (Key => K.Right, others => <>);
            end if;
         when 8 =>
            if Chosen = Text ("page") & " 5" then
               Stage := 9;
               Send := (Key => K.Enter, others => <>);
            end if;
         when 9 =>
            if Page = 5 and then not Overview_Open then
               Stage := 10;
               Send := (Key => K.E, Primary => True, others => <>);
            end if;
         when others =>
            Click_Steps (Page, Send);
      end case;
   end Overview_Steps;
   --  The sidebar's close button, in its title band below the toolbar, as Files' tree panel has one.
   function Close_Button return Guikit.Draw.Accessibility_Node is
   begin
      for N of Tree loop
         if N.Role = Guikit.Draw.Role_Button and then To_String (N.Name) = Text ("toggle_sidebar") and then N.Y >= 76
         then
            return N;
         end if;
      end loop;
      raise Program_Error with "no sidebar close button" & Stage'Image;
   end Close_Button;
   --  A press on the close button hides the sidebar and its thumbnails.
   procedure Close_Steps (Send : out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 12 =>
            if not Overview_Open and then First_Thumb /= "" then
               Target := Close_Button;
               Assert (Target.X < 200, "the close button in the sidebar" & Target.X'Image);
               Stage := 13;
               Send := At_Item (Viewer_Desktop.Down);
            end if;
         when 13 =>
            Stage := 14;
            Send := At_Item (Viewer_Desktop.Up);
         when others =>
            if First_Thumb = "" then
               Stage := 15;
               Send.Stop := True;
            end if;
      end case;
   end Close_Steps;
   procedure Click_Steps (Page : Natural; Send : out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 10 =>
            if Overview_Open then
               Target := Item (Text ("page") & " 9");
               Stage := 11;
               Send := At_Item (Viewer_Desktop.Down);
            end if;
         when 11 =>
            Assert (Page = 9 and then not Overview_Open, "a click in the overview shows its page" & Page'Image);
            Stage := 12;
            Send := At_Item (Viewer_Desktop.Up);
         when others =>
            Close_Steps (Send);
      end case;
   end Click_Steps;
   procedure Inspect (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input) is
      pragma Unreferenced (Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded overview" & Stage'Image);
      if Stage <= 5 then
         Sidebar_Steps (Active, Page, Send);
      elsif Stage < 15 then
         Overview_Steps (Page, Send);
      end if;
   end Inspect;
begin
   declare
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Path);
      Pdflib.Byte_Array'Write (Stream (Output), Fixture_PDFs.Blank_Pages (12));
      Close (Output);
   end;
   Inputs.Append (Path);
   begin
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Observe_Tree => Capture'Access)
              and then Stage = 15, "overview" & Stage'Image);
   exception
      when others =>  --  AQ: audited exception boundary. Remove the generated document and propagate.
         Ada.Directories.Delete_File (Path);
         raise;
   end;
   Ada.Directories.Delete_File (Path);
end Overview_Check;
