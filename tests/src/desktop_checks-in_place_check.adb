with Hostkit.Metadata;
with Pdflib.Annotations;
with Pdflib.Diagnostics;
with Pdflib.Documents;
with Pdflib.Limits;

separate (Desktop_Checks)
procedure In_Place_Check is
   use type Guikit.Draw.Accessibility_Role;
   use type Ada.Directories.File_Size;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/place-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/noted.pdf";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage, Waited : Natural := 0;
   First_Size : Ada.Directories.File_Size := 0;
   W : Pdflib.Testing.Writer.Writer;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   function Shows (Value : String) return Boolean is
     (for some N of Tree => Ada.Strings.Unbounded.Index (N.Name, Value) > 0);
   function Find (Name : String) return Natural is
   begin
      for I in 1 .. Tree.Last_Index loop
         if Tree (I).Role = Guikit.Draw.Role_Menu_Item and then Ada.Strings.Unbounded.To_String (Tree (I).Name) = Name
           and then Tree (I).Enabled
         then
            return I;
         end if;
      end loop;
      return 0;
   end Find;
   procedure Run (Key : String; Send : in out Viewer_Desktop.Input; Next : Natural) is
   begin
      if not (for some N of Tree => N.Role = Guikit.Draw.Role_Menu_Item) then
         Send.Key := K.F1;
      elsif Find (Text (Key)) = 0 then
         Seek (Tree, Text (Key), Send);
      else
         Send.Activate := Find (Text (Key));
         Stage := Next;
      end if;
   end Run;
   --  A note with the text Letter, from stage From.
   procedure Note (Letter : Wide_Wide_Character; From : Natural; Send : in out Viewer_Desktop.Input) is
   begin
      case Stage - From is
         when 0 =>
            Send.Key := K.N;
            Send.Primary := True;
         when 1 => Send.Character_Input := Letter;
         when others => Send.Key := K.Enter;
      end case;
      Stage := Stage + 1;
   end Note;
   --  The first save asks, and the tab reopens the replaced file.
   procedure First_Save (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 4 => Run ("save_in_place", Send, 5);
         when 5 =>
            if Shows (Text ("save_in_place_hint")) then
               Send.Key := K.Enter;
               Stage := 6;
            end if;
         when 6 =>
            if Shows (Text ("saved_in_place")) then
               First_Size := Ada.Directories.Size (Source);
               Stage := 7;
            end if;
         when 7 =>
            Waited := Waited + 1;
            if Waited > 60 and then Shows (Text ("page") & " 1 / 1") then
               Stage := 8;
            end if;
         when others => null;
      end case;
   end First_Save;
   procedure Inspect
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded in-place check" & Stage'Image);
      case Stage is
         when 0 =>
            if Index > 30 and then Shows (Text ("page") & " 1 / 1") then
               Stage := 1;
            end if;
         when 1 .. 3 => Note ('A', 1, Send);
         when 4 .. 7 => First_Save (Send);
         when 8 .. 10 => Note ('B', 8, Send);
         when 11 => Run ("save_in_place", Send, 12);
         when 12 =>
            Assert (not Shows (Text ("save_in_place_hint")), "a second save does not ask again");
            if Ada.Directories.Size (Source) > First_Size then
               Send.Stop := True;
               Stage := 13;
            end if;
         when others => null;
      end case;
   end Inspect;
begin
   Ada.Directories.Create_Directory (Folder);
   W.Header;
   W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
   W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
   W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 300] /Resources << >> >>");
   W.Classic_Xref ("<< /Size 4 /Root 1 0 R >>");
   declare
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Source);
      Pdflib.Byte_Array'Write (Stream (Output), Pdflib.Testing.Writer.Bytes (W));
      Close (Output);
   end;
   Assert (Hostkit.Metadata.Set_Permissions (Source, 8#640#), "source mode");
   Inputs.Append (Source);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 13,
           "marks saved into the PDF" & Stage'Image);
   declare
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Annotations.Annotation_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Known : Boolean;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Source));
   begin
      Assert (Hostkit.Metadata.File_Permission_Bits (Source, Known) = 8#640# and then Known,
              "the replaced file keeps its mode");
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "the saved PDF opens " & Result'Image);
      Pdflib.Annotations.Get_Annotations (Doc, 1, List, Messages, Result);
      Assert (List.Length = 2, "each note is in the file once" & List.Length'Image);
   end;
   declare
      Left : Natural := 0;
      Names : Ada.Strings.Unbounded.Unbounded_String;
      procedure Count (Item : Ada.Directories.Directory_Entry_Type) is
         Name : constant String := Ada.Directories.Simple_Name (Item);
      begin
         if Name not in "settings.toml" | "settings.toml.bak" | "writer.lock" then
            Left := Left + 1;
            Ada.Strings.Unbounded.Append (Names, " " & Name);
         end if;
      end Count;
   begin
      Ada.Directories.Search (Folder & "/state", "*", [Ada.Directories.Ordinary_File => True, others => False],
                              Count'Access);
      Assert (Left = 0, "the saved marks leave no state behind:" & Ada.Strings.Unbounded.To_String (Names));
   end;
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end In_Place_Check;
