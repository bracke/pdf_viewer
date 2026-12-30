with Ada.Strings.Fixed;
with Pdflib.Annotations;
with Pdflib.Diagnostics;
with Pdflib.Documents;
with Pdflib.Geometry;
with Pdflib.Limits;

separate (Desktop_Checks)
procedure Annotation_Frame_Check is
   use type Guikit.Draw.Accessibility_Role;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/frame-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/framed.pdf";
   Target : constant String := Folder & "/copy.pdf";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage, Typed_Count : Natural := 0;
   Checked : Boolean := False;
   W : Pdflib.Testing.Writer.Writer;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   function Shows (Value : String) return Boolean is
     (for some N of Tree => Ada.Strings.Unbounded.Index (N.Name, Value) > 0);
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
   function Find_Page return Positive is
   begin
      for I in 1 .. Tree.Last_Index loop
         if Tree (I).Role = Guikit.Draw.Role_Document then
            return I;
         end if;
      end loop;
      Assert (False, "page node");
      return 1;
   end Find_Page;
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
   --  A pointer event this far from the middle of the page.
   procedure Point (Kind : Viewer_Desktop.Pointer_Action; DX : Integer; Send : out Viewer_Desktop.Input) is
   begin
      Send := (Pointer => Kind, X => Tree (Find_Page).X + Tree (Find_Page).Width / 2 + DX,
               Y => Tree (Find_Page).Y + Tree (Find_Page).Height / 2, others => <>);
      Stage := Stage + 1;
   end Point;
   --  Give the note the pen colour, then drag the square, which covers the middle of the page, to the right.
   procedure Change_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 2 =>
            Send.Select_Node := Node ("Old note");
            Stage := 3;
         when 3 => Run ("recolour_annotation", Send, 4);
         when 4 =>
            Assert (Checked or else Shows (Text ("annotation_recoloured")), "the note takes the pen colour");
            Checked := True;
            Run ("adjust_drawings", Send, 5);
         when 5 => Point (Viewer_Desktop.Down, 0, Send);
         when 6 =>
            Assert (Shows (Text ("annotation_held")), "the square is held");
            Point (Viewer_Desktop.Move, 20, Send);
         when 7 => Point (Viewer_Desktop.Move, 40, Send);
         when 8 => Point (Viewer_Desktop.Up, 40, Send);
         when others => null;
      end case;
   end Change_Steps;
   procedure Copy_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 9 =>
            Assert (Checked or else Shows (Text ("annotation_moved")), "the square moves in copies");
            Checked := True;
            Run ("export_pdf", Send, 10);
         when 10 =>
            Send.Character_Input := Wide_Wide_Character'Val (Character'Pos (Target (Target'First + Typed_Count)));
            Typed_Count := Typed_Count + 1;
            if Typed_Count = Target'Length then
               Stage := 11;
            end if;
         when 11 =>
            Send.Key := K.Enter;
            Stage := 12;
         when 12 =>
            if Shows (Text ("exported")) then
               Send.Stop := True;
               Stage := 13;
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
      Assert (Index < 3_000, "bounded annotation frame check" & Stage'Image);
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
         when 2 .. 3 => Change_Steps (Send);
         when 4 =>
            Change_Steps (Send);
            if Stage = 5 then
               Checked := False;
            end if;
         when 5 .. 8 => Change_Steps (Send);
         when 9 .. 12 => Copy_Steps (Send);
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
   W.Object (5, "<< /Type /Annot /Subtype /Square /Rect [100 100 300 300] /Contents (Square note) >>");
   W.Object (6, "<< /Type /Annot /Subtype /Text /Rect [10 370 30 390] /Contents (Old note) >>");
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
                                Observe_Tree => Capture'Access) and then Stage = 13,
           "moved and recoloured annotations saved" & Stage'Image);
   declare
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Annotations.Annotation_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Target));
      Square : Pdflib.Geometry.Rectangle;
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "copy opens " & Result'Image);
      Pdflib.Annotations.Get_Annotations (Doc, 1, List, Messages, Result);
      Assert (List.Length = 2, "both annotations in the copy" & List.Length'Image);
      Square := List.Element (1).Rect;
      Assert (Square.Lower_Left.X > 110.0 and then abs (Pdflib.Geometry.Width (Square) - 200.0) < 0.5
              and then abs (Square.Lower_Left.Y - 100.0) < 0.5,
              "the square moved right, keeping its size" & Square.Lower_Left.X'Image);
      Assert (Ada.Strings.Fixed.Index (Data, "/C[", Going => Ada.Strings.Backward) > 0,
              "the note has its new colour");
   end;
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Annotation_Frame_Check;
