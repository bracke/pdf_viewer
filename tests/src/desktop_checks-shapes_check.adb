with Ada.Strings.Fixed;
with Pdflib.Annotations;
with Pdflib.Diagnostics;
with Pdflib.Documents;
with Pdflib.Limits;

separate (Desktop_Checks)
procedure Shapes_Check is
   use type Guikit.Draw.Accessibility_Role;
   use type Pdflib.Annotations.Annotation_Kind;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/shapes-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/shapes.pdf";
   Target : constant String := Folder & "/copy.pdf";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage, Typed_Count : Natural := 0;
   W : Pdflib.Testing.Writer.Writer;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   function Shows (Value : String) return Boolean is
     (for some N of Tree => Ada.Strings.Unbounded.Index (N.Name, Value) > 0);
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
   --  The canvas, whose middle is the page's.
   function Canvas return Positive is
   begin
      for I in 1 .. Tree.Last_Index loop
         if Tree (I).Role = Guikit.Draw.Role_Document then
            return I;
         end if;
      end loop;
      Assert (False, "page node");
      return 1;
   end Canvas;
   procedure Point (Kind : Viewer_Desktop.Pointer_Action; DX, DY : Integer; Send : out Viewer_Desktop.Input) is
   begin
      Send := (Pointer => Kind, X => Tree (Canvas).X + Tree (Canvas).Width / 2 + DX,
               Y => Tree (Canvas).Y + Tree (Canvas).Height / 2 + DY, others => <>);
      Stage := Stage + 1;
   end Point;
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
   --  Click three corners of a triangle, then near the first to close it.
   procedure Polygon_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 1 => Run ("draw_polygon", Send, 2);
         when 2 =>
            Assert (Shows (Text ("draw_hint_polygon")), "polygon tool chosen");
            Point (Viewer_Desktop.Down, -80, -40, Send);
         when 3 => Point (Viewer_Desktop.Up, -80, -40, Send);
         when 4 => Point (Viewer_Desktop.Down, 0, -40, Send);
         when 5 => Point (Viewer_Desktop.Up, 0, -40, Send);
         when 6 => Point (Viewer_Desktop.Down, -40, -100, Send);
         when 7 => Point (Viewer_Desktop.Up, -40, -100, Send);
         when 8 => Point (Viewer_Desktop.Down, -78, -38, Send);
         when 9 => Point (Viewer_Desktop.Up, -78, -38, Send);
         when others =>
            Assert (Shows (Text ("mark_added")), "the triangle closed and kept");
            Stage := 11;
      end case;
   end Polygon_Steps;
   --  Drag a stamp's box and accept the proposed text.
   procedure Stamp_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 11 => Run ("add_stamp", Send, 12);
         when 12 => Point (Viewer_Desktop.Down, -100, 40, Send);
         when 13 => Point (Viewer_Desktop.Move, 0, 60, Send);
         when 14 => Point (Viewer_Desktop.Up, 100, 90, Send);
         when others =>
            Assert (Find (Guikit.Draw.Role_Text_Input, Text ("stamp_text")) > 0
                    and then Ada.Strings.Unbounded.To_String
                               (Tree (Find (Guikit.Draw.Role_Text_Input, Text ("stamp_text"))).Description)
                             = Text ("stamp_default"), "the stamp proposes its text");
            Send.Key := K.Enter;
            Stage := 16;
      end case;
   end Stamp_Steps;
   procedure Inspect
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded shapes check" & Stage'Image);
      case Stage is
         when 0 =>
            if Index > 30 and then Shows (Text ("page") & " 1 / 1") then
               Stage := 1;
            end if;
         when 1 .. 10 => Polygon_Steps (Send);
         when 11 .. 15 => Stamp_Steps (Send);
         when 16 => Run ("export_pdf", Send, 17);
         when 17 =>
            Send.Character_Input := Wide_Wide_Character'Val (Character'Pos (Target (Target'First + Typed_Count)));
            Typed_Count := Typed_Count + 1;
            if Typed_Count = Target'Length then
               Stage := 18;
            end if;
         when 18 =>
            Send.Key := K.Enter;
            Stage := 19;
         when 19 =>
            if Shows (Text ("exported")) then
               Send.Stop := True;
               Stage := 20;
            end if;
         when others => null;
      end case;
   end Inspect;
begin
   Ada.Directories.Create_Directory (Folder);
   W.Header;
   W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
   W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
   W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 400] /Resources << >> /Contents 4 0 R >>");
   W.Stream (4, "", "");
   W.Classic_Xref ("<< /Size 5 /Root 1 0 R >>");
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
                                Observe_Tree => Capture'Access) and then Stage = 20,
           "drew shapes and saved" & Stage'Image);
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
      Assert (List.Length = 2 and then List.Element (1).Kind = Pdflib.Annotations.Polygon
              and then List.Element (2).Kind = Pdflib.Annotations.Stamp,
              "a polygon and a stamp in the copy" & List.Length'Image);
      Assert (Ada.Strings.Fixed.Index (Data, "/Name/Approved") > 0, "the default stamp is the standard Approved");
   end;
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Shapes_Check;
