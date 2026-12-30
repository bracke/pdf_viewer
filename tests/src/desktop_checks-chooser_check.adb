with Fixture_PDFs;
separate (Desktop_Checks)
--  The file chooser lists a folder as Files does: breadcrumbs of its path above a row per entry, folders first. A
--  click on a row opens a folder or a PDF, a click on a breadcrumb goes back to its folder.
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
   function Find (Role : Guikit.Draw.Accessibility_Role; Value : String) return Boolean is
   begin
      for N of Tree loop
         if N.Role = Role and then N.Name = Ada.Strings.Unbounded.To_Unbounded_String (Value) then
            Target := N;
            return True;
         end if;
      end loop;
      return False;
   end Find;
   function At_Target (Pointer : Viewer_Desktop.Pointer_Action) return Viewer_Desktop.Input is
     (Pointer => Pointer, X => Target.X + Target.Width / 2, Y => Target.Y + Target.Height / 2, others => <>);
   --  Press on the node named Value in Role, then release, then go on at Next.
   procedure Click (Role : Guikit.Draw.Accessibility_Role; Value : String; Next : Natural;
                    Send : out Viewer_Desktop.Input) is
   begin
      Assert (Find (Role, Value), "chooser shows " & Value & " in " & Names (Role));
      Send := At_Target (Viewer_Desktop.Down);
      Stage := Next;
   end Click;
   --  Ctrl+O opens the chooser on the working folder; the keys walk to the test's folder and Enter opens it.
   procedure Walk_In (Active : Snapshot; Send : out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 0 =>
            if Active.Pages > 0 then
               Stage := 1;
               Send := Key (K.O, True);
            end if;
         when 1 =>
            if Find (Guikit.Draw.Role_List_Item, "..") then
               Assert (Shown = Ada.Directories.Simple_Name (Ada.Directories.Full_Name (".")),
                       "the path bar ends with the folder shown: " & Names (Guikit.Draw.Role_Button));
               Assert ((for some N of Tree => N.Role = Guikit.Draw.Role_Button
                          and then Target.Y >= N.Y + N.Height), "the rows below the path bar");
               Stage := 2;
            end if;
         when 2 =>
            Send := Key (if (for some N of Tree => N.Role = Guikit.Draw.Role_List_Item and then N.Selected
                               and then N.Name = Ada.Strings.Unbounded.To_Unbounded_String (Name))
                         then K.Enter else K.Down);
            if Send.Key = K.Enter then
               Stage := 3;
            end if;
         when others => null;
      end case;
   end Walk_In;
   procedure Steps (Send : out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 3 =>
            if Shown = Name then
               Assert (Names (Guikit.Draw.Role_List_Item) = "|..|inner|a.pdf", "folders first, then the PDFs: "
                       & Names (Guikit.Draw.Role_List_Item));
               Click (Guikit.Draw.Role_List_Item, "inner", 4, Send);
            end if;
         when 4 | 6 | 8 =>
            Send := At_Target (Viewer_Desktop.Up);
            Stage := Stage + 1;
         when 5 =>
            if Shown = "inner" then
               Assert (Names (Guikit.Draw.Role_List_Item) = "|..", "the empty folder lists its parent");
               Click (Guikit.Draw.Role_Button, Name, 6, Send);
            end if;
         when 7 =>
            if Shown = Name then
               Click (Guikit.Draw.Role_List_Item, "a.pdf", 8, Send);
            end if;
         when others =>
            if not Find (Guikit.Draw.Role_List_Item, "..") and then Find (Guikit.Draw.Role_Tab, "a.pdf") then
               Stage := 10;
               Send.Stop := True;
            end if;
      end case;
   end Steps;
   procedure Inspect
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 2_000, "bounded chooser check" & Stage'Image);
      if Stage < 3 then
         Walk_In (Active, Send);
      else
         Steps (Send);
      end if;
   end Inspect;
   procedure Write (Path : String) is
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Path);
      Pdflib.Byte_Array'Write (Stream (Output), Fixture_PDFs.Blank_Pages (1));
      Close (Output);
   end Write;
begin
   Ada.Directories.Create_Directory (Folder);
   Ada.Directories.Create_Directory (Folder & "/inner");
   Write (Folder & "/a.pdf");
   Inputs.Append (Root & "tests/fixtures/basic.pdf");
   begin
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "-state",
                                   Observe_Tree => Capture'Access) and then Stage = 10, "chooser" & Stage'Image);
   exception
      when others =>  --  AQ: audited exception boundary. Remove the generated folder and propagate.
         Ada.Directories.Delete_Tree (Folder);
         if Ada.Directories.Exists (Folder & "-state") then
            Ada.Directories.Delete_Tree (Folder & "-state");
         end if;
         raise;
   end;
   Ada.Directories.Delete_Tree (Folder);
   if Ada.Directories.Exists (Folder & "-state") then
      Ada.Directories.Delete_Tree (Folder & "-state");
   end if;
end Chooser_Check;
