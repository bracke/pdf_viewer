with Ada.Strings.Wide_Wide_Unbounded;
with Pdflib.Annotations;
with Pdflib.Diagnostics;
with Pdflib.Documents;
with Pdflib.Limits;

separate (Desktop_Checks)
procedure Annotation_Edit_Check is
   use type Guikit.Draw.Accessibility_Role;
   use type Pdflib.Annotations.Annotation_Kind;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/annotation-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/annotated.pdf";
   Target : constant String := Folder & "/copy.pdf";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage, Typed_Count : Natural := 0;
   --  Whether the current stage's checks before opening the menu are done.
   Checked : Boolean := False;
   W : Pdflib.Testing.Writer.Writer;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   function Shows (Value : String) return Boolean is
     (for some N of Tree => Ada.Strings.Unbounded.Index (N.Name, Value) > 0);
   --  The node whose name ends with Value, or 0.
   function Node (Value : String) return Natural is
   begin
      for I in 1 .. Tree.Last_Index loop
         declare
            Name : constant String := Ada.Strings.Unbounded.To_String (Tree (I).Name);
         begin
            if Name'Length >= Value'Length and then Name (Name'Last - Value'Length + 1 .. Name'Last) = Value then
               return I;
            end if;
         end;
      end loop;
      return 0;
   end Node;
   function Find (Role : Guikit.Draw.Accessibility_Role; Name : String) return Natural is
   begin
      for I in 1 .. Tree.Last_Index loop
         if Tree (I).Role = Role and then Ada.Strings.Unbounded.To_String (Tree (I).Name) = Name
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
      elsif Find (Guikit.Draw.Role_Menu_Item, Text (Key)) = 0 then
         Seek (Tree, Text (Key), Send);
      else
         Send.Activate := Find (Guikit.Draw.Role_Menu_Item, Text (Key));
         Stage := Next;
      end if;
   end Run;
   --  The note's text as the dialog shows it.
   function Field_Text return String is
     (Ada.Strings.Unbounded.To_String
        (Tree (Find (Guikit.Draw.Role_Text_Input, Text ("annotation_text"))).Description));
   --  Give the note new text, take the change back, then give it the text again.
   procedure Note_Steps (Send : in out Viewer_Desktop.Input) is
      Extra : constant String := " updated";
   begin
      case Stage is
         when 2 =>
            Send.Select_Node := Node ("Old note");
            Stage := 3;
         when 3 | 9 => Run ("edit_annotation", Send, Stage + 1);
         when 4 | 10 =>
            Assert (Find (Guikit.Draw.Role_Text_Input, Text ("annotation_text")) > 0
                    and then Field_Text = "Old note", "the dialog holds the annotation's text");
            Stage := Stage + 1;
         when 5 | 11 =>
            Send.Character_Input := Wide_Wide_Character'Val (Character'Pos (Extra (Extra'First + Typed_Count)));
            Typed_Count := Typed_Count + 1;
            if Typed_Count = Extra'Length then
               Typed_Count := 0;
               Stage := Stage + 1;
            end if;
         when 6 | 12 =>
            Send.Key := K.Enter;
            Stage := Stage + 1;
         when 7 =>
            Assert (Checked or else (Shows (Text ("annotation_retexted"))
                                     and then Node (Text ("annotation_retexted_row") & "  Old note updated") > 0),
                    "the row shows the new text");
            Checked := True;
            Run ("restore_annotation", Send, 8);
         when 8 =>
            Assert (Shows (Text ("annotation_restored")) and then Node ("Old note updated") = 0,
                    "the change taken back");
            Checked := False;
            Stage := 9;
         when others => null;
      end case;
   end Note_Steps;
   --  Remove the square, then save the annotated copy.
   procedure Copy_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 13 =>
            Assert (Node (Text ("annotation_retexted_row") & "  Old note updated") > 0, "the text given again");
            Send.Select_Node := Node ("Square note");
            Stage := 14;
         when 14 => Run ("remove_annotation", Send, 15);
         when 15 =>
            Assert (Checked or else (Shows (Text ("annotation_removed"))
                                     and then Node (Text ("annotation_removed_row") & "  Square note") > 0),
                    "the square is removed");
            Checked := True;
            Run ("export_pdf", Send, 16);
         when 16 =>
            Send.Character_Input := Wide_Wide_Character'Val (Character'Pos (Target (Target'First + Typed_Count)));
            Typed_Count := Typed_Count + 1;
            if Typed_Count = Target'Length then
               Stage := 17;
            end if;
         when 17 =>
            Send.Key := K.Enter;
            Stage := 18;
         when 18 =>
            if Shows (Text ("exported")) then
               Send.Stop := True;
               Stage := 19;
            end if;
         when others => null;
      end case;
   end Copy_Steps;
   procedure Inspect
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded annotation check" & Stage'Image);
      case Stage is
         when 0 =>
            if Index > 30 and then Shows (Text ("page") & " 1 / 1") then
               Send.Key := K.F4;
               Stage := 1;
            end if;
         when 1 =>
            if Node ("Square note") > 0 and then Node ("Old note") > 0 then
               Stage := 2;
            end if;
         when 2 .. 12 => Note_Steps (Send);
         when 13 .. 18 => Copy_Steps (Send);
         when others => null;
      end case;
   end Inspect;
begin
   Ada.Directories.Create_Directory (Folder);
   W.Header;
   W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
   W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
   W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 400] /Resources << >> /Contents 4 0 R"
             & " /Annots [5 0 R 6 0 R] >>");
   W.Stream (4, "", "");
   W.Object (5, "<< /Type /Annot /Subtype /Square /Rect [20 20 100 100] /Contents (Square note) >>");
   W.Object (6, "<< /Type /Annot /Subtype /Text /Rect [200 200 220 220] /Contents (Old note) >>");
   W.Classic_Xref ("<< /Size 7 /Root 1 0 R >>");
   declare
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Source);
      Pdflib.Byte_Array'Write (Stream (Output), Pdflib.Testing.Writer.Bytes (W));
      Close (Output);
   end;
   Inputs.Append (Source);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 19,
           "changed annotations and saved" & Stage'Image);
   declare
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Annotations.Annotation_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Target));
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "copy opens " & Result'Image);
      Pdflib.Annotations.Get_Annotations (Doc, 1, List, Messages, Result);
      Assert (List.Length = 1 and then List.Element (1).Kind = Pdflib.Annotations.Text
              and then Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (List.Element (1).Contents.Text)
                       = "Old note updated",
              "only the note, with its new text, in the copy" & List.Length'Image);
   end;
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Annotation_Edit_Check;
