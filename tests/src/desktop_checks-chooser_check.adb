with Fixture_PDFs;
separate (Desktop_Checks)
--  The file chooser is a dialog over the document in which a folder is listed as Files' Details view lists it:
--  Back, Forward and Up beside breadcrumbs of its path, headings that sort, a row per entry with folders first, and
--  a name field beside Cancel and Open. A click on a row opens a folder or a PDF, on a breadcrumb its folder; Back and
--  Forward retrace the folders visited; typing chooses the entry the name begins, and Open opens it.
procedure Chooser_Check is
   use type Ada.Strings.Unbounded.Unbounded_String;
   use type Guikit.Draw.Accessibility_Role, K.Key;
   Name : constant String := "chooser-" & Viewer_Files.Random_ID;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/" & Name;
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage : Natural := 0;
   Target : Guikit.Draw.Accessibility_Node;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   function Key (Code : K.Key; Primary : Boolean := False) return Viewer_Desktop.Input is
     (Key => Code, Primary => Primary, others => <>);
   --  The names of the nodes in Role, in order, between bars.
   function Names (Role : Guikit.Draw.Accessibility_Role) return String is
      Result : Ada.Strings.Unbounded.Unbounded_String;
   begin
      for N of Tree loop
         if N.Role = Role then
            Ada.Strings.Unbounded.Append (Result, "|" & N.Name);
         end if;
      end loop;
      return Ada.Strings.Unbounded.To_String (Result);
   end Names;
   --  The last breadcrumb: the folder shown.
   function Shown return String is
      Result : Ada.Strings.Unbounded.Unbounded_String;
   begin
      for N of Tree loop
         if N.Role = Guikit.Draw.Role_Button and then Ada.Strings.Unbounded.Length (N.Description) > 0 then
            Result := N.Name;
         end if;
      end loop;
      return Ada.Strings.Unbounded.To_String (Result);
   end Shown;
   --  The node in Role whose name is Value, or begins with it; it becomes the target.
   function Find (Role : Guikit.Draw.Accessibility_Role; Value : String; Prefix : Boolean := False) return Boolean
   is
   begin
      for N of Tree loop
         if N.Role = Role and then (N.Name = Ada.Strings.Unbounded.To_Unbounded_String (Value)
                                    or else (Prefix and then Ada.Strings.Unbounded.Index (N.Name, Value) = 1))
         then
            Target := N;
            return True;
         end if;
      end loop;
      return False;
   end Find;
   --  The name of the entry chosen, or "".
   function Chosen return String is
   begin
      for N of Tree loop
         if N.Role = Guikit.Draw.Role_List_Item and then N.Selected then
            return Ada.Strings.Unbounded.To_String (N.Name);
         end if;
      end loop;
      return "";
   end Chosen;
   function Enabled (Value : String) return Boolean is
     (Find (Guikit.Draw.Role_Button, Text (Value)) and then Target.Enabled);
   function At_Target (Pointer : Viewer_Desktop.Pointer_Action) return Viewer_Desktop.Input is
     (Pointer => Pointer, X => Target.X + Target.Width / 2, Y => Target.Y + Target.Height / 2, others => <>);
   --  Press on the node named Value in Role, or the one whose name begins with it, then go on at Next, which lets go.
   procedure Click (Role : Guikit.Draw.Accessibility_Role; Value : String; Next : Natural;
                    Send : out Viewer_Desktop.Input; Prefix : Boolean := False) is
   begin
      Assert (Find (Role, Value, Prefix), "chooser shows " & Value & " in " & Names (Role));
      Send := At_Target (Viewer_Desktop.Down);
      Stage := Next;
   end Click;
   --  The chooser as it first opens: over the document, centred, its path ending with the folder, its headings,
   --  and nowhere yet to go back or forward to.
   procedure Check_Dialog (Quads : Natural) is
   begin
      Assert (Quads > 0, "the chooser is a dialog over the document");
      Assert (Find (Guikit.Draw.Role_Dialog, Text ("open_file")) and then Target.X > 0 and then Target.Y > 0,
              "the chooser dialog centred in the window");
      Assert (Shown = Ada.Directories.Simple_Name (Ada.Directories.Full_Name (".")),
              "the path bar ends with the folder shown: " & Names (Guikit.Draw.Role_Button));
      Assert (Find (Guikit.Draw.Role_Button, Text ("chooser_name"), Prefix => True)
              and then Find (Guikit.Draw.Role_Button, Text ("chooser_modified"))
              and then Find (Guikit.Draw.Role_Button, Text ("chooser_size")), "the Details headings");
      Assert (not Enabled ("go_back") and then not Enabled ("go_forward") and then Enabled ("chooser_up"),
              "nowhere to go back or forward to yet");
   end Check_Dialog;
   --  Ctrl+O opens the chooser over the document, on the working folder; the keys walk to the test's folder and
   --  Enter opens it.
   procedure Walk_In (Active : Snapshot; Quads : Natural; Send : out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 0 =>
            if Active.Pages > 0 then
               Stage := 1;
               Send := Key (K.O, True);
            end if;
         when 1 =>
            if Find (Guikit.Draw.Role_List_Item, "..") then
               Check_Dialog (Quads);
               Stage := 2;
            end if;
         when 2 =>
            Send := Key (if Chosen = Name then K.Enter else K.Down);
            if Send.Key = K.Enter then
               Stage := 3;
            end if;
         when others => null;
      end case;
   end Walk_In;
   --  In the test's folder: the PDFs sorted by size, then into the empty folder.
   procedure Sort_And_Enter (Send : out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 3 =>
            if Shown = Name then
               Assert (Names (Guikit.Draw.Role_List_Item) = "|..|inner|a.pdf|b.pdf", "folders first, then the PDFs "
                       & "by name: " & Names (Guikit.Draw.Role_List_Item));
               Click (Guikit.Draw.Role_Button, Text ("chooser_size"), 4, Send);
            end if;
         when 5 =>
            Assert (Names (Guikit.Draw.Role_List_Item) = "|..|inner|b.pdf|a.pdf", "the smallest PDF first: "
                    & Names (Guikit.Draw.Role_List_Item));
            Click (Guikit.Draw.Role_List_Item, "inner", 6, Send);
         when others => null;
      end case;
   end Sort_And_Enter;
   --  Back, Forward and a breadcrumb retrace the folders.
   procedure Retrace (Send : out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 7 =>
            if Shown = "inner" then
               Assert (Names (Guikit.Draw.Role_List_Item) = "|..", "the empty folder lists its parent");
               Assert (Enabled ("go_back") and then not Enabled ("go_forward"), "back to where the chooser was");
               Click (Guikit.Draw.Role_Button, Text ("go_back"), 8, Send);
            end if;
         when 9 =>
            if Shown = Name then
               Assert (Enabled ("go_forward"), "forward again to where Back left");
               Click (Guikit.Draw.Role_Button, Text ("go_forward"), 10, Send);
            end if;
         when 11 =>
            if Shown = "inner" then
               Click (Guikit.Draw.Role_Button, Name, 12, Send);
            end if;
         when others => null;
      end case;
   end Retrace;
   --  Back in the test's folder through its breadcrumb: a typed name chooses b.pdf, which Open opens.
   procedure Type_And_Open (Send : out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 13 =>
            if Shown = Name then
               Assert (not Enabled ("go_forward"), "a new folder forgets what lay forward");
               Send := (Character_Input => 'b', others => <>);
               Stage := 15;
            end if;
         when 15 =>
            Assert (Chosen = "b.pdf" and then Find (Guikit.Draw.Role_Text_Input, "b"),
                    "typing chooses the entry it begins: " & Chosen);
            Click (Guikit.Draw.Role_Button, Text ("open"), 17, Send);
         when others =>
            if not Find (Guikit.Draw.Role_List_Item, "..") and then Find (Guikit.Draw.Role_Tab, "b.pdf") then
               Stage := 20;
               Send.Stop := True;
            end if;
      end case;
   end Type_And_Open;
   procedure Steps (Send : out Viewer_Desktop.Input) is
   begin
      if Stage in 4 | 6 | 8 | 10 | 12 | 14 | 17 then
         Send := At_Target (Viewer_Desktop.Up);
         Stage := Stage + 1;
      elsif Stage < 7 then
         Sort_And_Enter (Send);
      elsif Stage < 13 then
         Retrace (Send);
      else
         Type_And_Open (Send);
      end if;
   end Steps;
   procedure Inspect
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Page, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 2_000, "bounded chooser check" & Stage'Image);
      if Stage < 3 then
         Walk_In (Active, Quads, Send);
      else
         Steps (Send);
      end if;
   end Inspect;
   procedure Write (Path : String; Pages : Positive) is
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Path);
      Pdflib.Byte_Array'Write (Stream (Output), Fixture_PDFs.Blank_Pages (Pages));
      Close (Output);
   end Write;
   procedure Remove (Path : String) is
   begin
      if Ada.Directories.Exists (Path) then
         Ada.Directories.Delete_Tree (Path);
      end if;
   end Remove;
   procedure Clean_Up is
   begin
      Remove (Folder);
      Remove (Folder & "-state");
   end Clean_Up;
begin
   Ada.Directories.Create_Directory (Folder);
   Ada.Directories.Create_Directory (Folder & "/inner");
   Write (Folder & "/a.pdf", 12);
   Write (Folder & "/b.pdf", 1);
   Inputs.Append (Root & "tests/fixtures/basic.pdf");
   begin
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "-state",
                                   Observe_Tree => Capture'Access) and then Stage = 20, "chooser" & Stage'Image);
   exception
      when others =>  --  AQ: audited exception boundary. Remove the generated folders and propagate.
         Clean_Up;
         raise;
   end;
   Clean_Up;
end Chooser_Check;
