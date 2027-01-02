with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Ada.Strings.Wide_Wide_Unbounded;
with Pdflib.Attachments;
with Pdflib.Diagnostics;
with Pdflib.Documents;
with Pdflib.Limits;
with Attachment_Fixture;

separate (Desktop_Checks)
procedure Attachment_Check is
   use type Guikit.Draw.Accessibility_Role;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/attach-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/attached.pdf";
   Target : constant String := Folder & "/saved.txt";
   Removed : constant String := Folder & "/removed.pdf";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage, Typed : Natural := 0;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   function Shows (Value : String) return Boolean is
     (for some N of Tree => Ada.Strings.Unbounded.Index (N.Name, Value) > 0);
   --  The page button of the pinned file, or 0.
   function Pin return Natural is
   begin
      for I in 1 .. Tree.Last_Index loop
         if Ada.Strings.Unbounded.To_String (Tree (I).Name) = Text ("save_attachment") & "  pin.bin" then
            return I;
         end if;
      end loop;
      return 0;
   end Pin;
   --  The enabled command named Name in the command list, or 0.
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
   --  The attached files of the PDF at Path by their names, or "!" when it does not open.
   function Files_Of (Path : String) return String is
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Path));
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Attachments.Attachment_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Names : Ada.Strings.Unbounded.Unbounded_String;
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      if Pdflib."=" (Result, Pdflib.Success) then
         Pdflib.Attachments.Get_Attachments (Doc, List, Messages, Result);
      end if;
      if Pdflib."/=" (Result, Pdflib.Success) then
         return "!";
      end if;
      for I in 1 .. Pdflib.Attachments.Length (List) loop
         Ada.Strings.Unbounded.Append
           (Names, Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode
              (Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (Pdflib.Attachments.Element (List, I).Name)) & ";");
      end loop;
      return Ada.Strings.Unbounded.To_String (Names);
   end Files_Of;
   function Holds (Name, Value : String) return Boolean is
     (for some N of Tree => Ada.Strings.Unbounded.To_String (N.Name) = Name
                              and then Ada.Strings.Unbounded.To_String (N.Description) = Value);
   --  Replace the proposed name with the target path, one key a frame, and save.
   procedure Type_Path (Send : in out Viewer_Desktop.Input) is
   begin
      if Stage = 2 then
         Assert (Typed > 0 or else Holds (Text ("attachment_hint"), "notes_1.txt"),
                 "save dialog with a safe name");
         Send.Key := K.Backspace;
         Typed := Typed + 1;
         if Typed = 11 then
            Typed := 0;
            Stage := 3;
         end if;
      elsif Typed < Target'Length then
         Typed := Typed + 1;
         Send.Character_Input := Wide_Wide_Character'Val (Character'Pos (Target (Typed)));
      else
         Send.Key := K.Enter;
         Stage := 4;
      end if;
   end Type_Path;
   procedure Inspect_Attached
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded attachment check" & Stage'Image);
      case Stage is
         when 0 =>
            if Shows (Text ("attachments_found")) and then Index > 30 then
               Send.Key := K.F4;
               Stage := 1;
            end if;
         when 1 =>
            if Shows (Text ("attachment") & "  ../notes:1.txt  5 B") then
               Send.Key := K.Enter;
               Stage := 2;
            end if;
         when 2 | 3 =>
            Type_Path (Send);
         when 4 =>
            --  The file chosen in Details left out of a copy; then a click on the pin icon on the page offers
            --  that file.
            if Shows (Text ("exported")) then
               Stage := 20;
            end if;
         when 20 =>
            if not (for some N of Tree => N.Role = Guikit.Draw.Role_Menu_Item) then
               Send.Key := K.F1;
            elsif Find (Text ("remove_attachment")) = 0 then
               Seek (Tree, Text ("remove_attachment"), Send);
            else
               Send.Activate := Find (Text ("remove_attachment"));
               Stage := 21;
            end if;
         when 21 =>
            if Shows (Text ("properties_target_hint")) then
               Typed := 0;
               Stage := 22;
            end if;
         when 22 =>
            Typed := Typed + 1;
            Send.Character_Input := Wide_Wide_Character'Val (Character'Pos (Removed (Typed)));
            if Typed = Removed'Length then
               Typed := 0;
               Stage := 23;
            end if;
         when 23 =>
            Send.Key := K.Enter;
            Stage := 24;
         when 24 =>
            if Shows (Text ("attachment_removed")) and then Pin > 0 then
               Send := (Pointer => Viewer_Desktop.Down, X => Tree (Pin).X + Tree (Pin).Width / 2,
                        Y => Tree (Pin).Y + Tree (Pin).Height / 2, others => <>);
               Stage := 5;
            end if;
         when 5 =>
            Send := (Pointer => Viewer_Desktop.Up, others => <>);
            Stage := 6;
         when 6 =>
            Assert (Holds (Text ("attachment_hint"), "pin.bin"), "pin opens the save dialog");
            Send.Key := K.Escape;
            Stage := 7;
            Send.Stop := True;
         when others => null;
      end case;
   end Inspect_Attached;
begin
   Ada.Directories.Create_Directory (Folder);
   declare
      Data : constant Pdflib.Byte_Array := Attachment_Fixture.Bytes;
   begin
      Assert (Viewer_Files.Write (Source, [for B of Data => Character'Val (B)]), "attachment source");
   end;
   Inputs.Append (Source);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Attached'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 7,
           "saved an attachment, and a copy without it" & Stage'Image);
   Assert (Files_Of (Removed) = "elsewhere.pdf;pin.bin;"
           and then Files_Of (Source) = "../notes:1.txt;elsewhere.pdf;pin.bin;",
           "the copy has the other files, the source all three: " & Files_Of (Removed));
   Assert (Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Target)) = "Hello", "attachment bytes");
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Attachment_Check;
