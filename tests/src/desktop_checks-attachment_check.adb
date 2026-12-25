with Attachment_Fixture;

separate (Desktop_Checks)
procedure Attachment_Check is
   Folder : constant String := Ada.Directories.Full_Name (".") & "/attach-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/attached.pdf";
   Target : constant String := Folder & "/saved.txt";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage, Typed : Natural := 0;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   function Shows (Value : String) return Boolean is
     (for some N of Tree => Ada.Strings.Unbounded.Index (N.Name, Value) > 0);
   function Holds (Name, Value : String) return Boolean is
     (for some N of Tree => Ada.Strings.Unbounded.To_String (N.Name) = Name
                              and then Ada.Strings.Unbounded.To_String (N.Description) = Value);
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
         when 2 =>
            Assert (Typed > 0 or else Holds (Text ("attachment_hint"), "notes_1.txt"),
                    "save dialog with a safe name");
            Send.Key := K.Backspace;
            Typed := Typed + 1;
            if Typed = 11 then
               Typed := 0;
               Stage := 3;
            end if;
         when 3 =>
            if Typed < Target'Length then
               Typed := Typed + 1;
               Send.Character_Input := Wide_Wide_Character'Val (Character'Pos (Target (Typed)));
            else
               Send.Key := K.Enter;
               Stage := 4;
            end if;
         when 4 =>
            if Shows (Text ("exported")) then
               Stage := 5;
               Send.Stop := True;
            end if;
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
                                Observe_Tree => Capture'Access) and then Stage = 5,
           "saved an attachment" & Stage'Image);
   Assert (Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Target)) = "Hello", "attachment bytes");
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Attachment_Check;
