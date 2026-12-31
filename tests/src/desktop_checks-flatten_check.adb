with Ada.Strings.Fixed;
with Pdflib.Annotations;
with Pdflib.Diagnostics;
with Pdflib.Display_Lists;
with Pdflib.Documents;
with Pdflib.Rendering;
with Pdflib.Limits;

separate (Desktop_Checks)
procedure Flatten_Check is
   use type Guikit.Draw.Accessibility_Role;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/flatten-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/square.pdf";
   Target : constant String := Folder & "/flat.pdf";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage, Typed_Count : Natural := 0;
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
   procedure Type_In (Value : String; Send : in out Viewer_Desktop.Input; Next : Natural) is
   begin
      Send.Character_Input := Wide_Wide_Character'Val (Character'Pos (Value (Value'First + Typed_Count)));
      Typed_Count := Typed_Count + 1;
      if Typed_Count = Value'Length then
         Typed_Count := 0;
         Stage := Next;
      end if;
   end Type_In;
   --  The flattened copy saved.
   procedure Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 1 => Run ("save_flattened", Send, 2);
         when 2 =>
            if Shows (Text ("flattened_hint")) then
               Stage := 3;
            end if;
         when 3 => Type_In (Target, Send, 4);
         when 4 =>
            Send.Key := K.Enter;
            Stage := 5;
         when 5 =>
            if Shows (Text ("exported")) and then Ada.Directories.Exists (Target) then
               Send.Stop := True;
               Stage := 6;
            end if;
         when others => null;
      end case;
   end Steps;
   procedure Inspect
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded flattened copy check" & Stage'Image);
      if Stage = 0 then
         if Index > 30 and then Shows (Text ("page") & " 1 / 1") then
            Stage := 1;
         end if;
      else
         Steps (Send);
      end if;
   end Inspect;
   --  One page of 200 by 200 with a blue square annotation and a filled-in text field, both with appearances, and
   --  the form that holds the field.
   function Square return Pdflib.Byte_Array is
      W : Pdflib.Testing.Writer.Writer;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R /AcroForm << /Fields [6 0 R] >> >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Contents 4 0 R /Annots [5 0 R 6 0 R] >>");
      W.Stream (4, "", "0 0 0 rg 10 180 5 5 re f");
      W.Object (5, "<< /Type /Annot /Subtype /Square /Rect [50 50 90 90] /AP << /N 7 0 R >> >>");
      W.Object (6, "<< /Type /Annot /Subtype /Widget /FT /Tx /T (name) /V (x) /Rect [120 50 160 70]"
                & " /AP << /N 8 0 R >> >>");
      W.Stream (7, "/BBox [0 0 40 40]", "0 0 1 rg 0 0 40 40 re f");
      W.Stream (8, "/BBox [0 0 40 20]", "0 1 0 rg 0 0 40 20 re f");
      W.Classic_Xref ("<< /Size 9 /Root 1 0 R >>");
      return W.Bytes;
   end Square;
   procedure Write (Path : String; Data : Pdflib.Byte_Array) is
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Path);
      Pdflib.Byte_Array'Write (Stream (Output), Data);
      Close (Output);
   end Write;
   --  How many annotations page 1 of the PDF at Path has.
   function Annotations_Of (Path : String) return Natural is
      Doc : Pdflib.Documents.Document;
      Items : Pdflib.Annotations.Annotation_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Path));
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "opens " & Path & " " & Result'Image);
      Pdflib.Annotations.Get_Annotations (Doc, 1, Items, Messages, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success), "annotations of " & Path & " " & Result'Image);
      return Items.Length;
   end Annotations_Of;
   --  The colour of page 1 of the PDF at Path, drawn without its annotations, at (X, Y) from the bottom left: 'b'
   --  for blue, 'g' for green, 'w' for white, else '?'.
   function Colour_At (Path : String; X, Y : Natural) return Character is
      use type Pdflib.Byte;
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Display_Lists.Display_List;
      Surface : Pdflib.Rendering.Surface;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Path));
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Pdflib.Display_Lists.Build (List, Doc, 1, Messages, Result, Annotations => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "builds " & Path & " " & Result'Image);
      Pdflib.Rendering.Render (List, 72.0, Surface, Messages, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success), "renders " & Path & " " & Result'Image);
      declare
         P : constant Pdflib.Rendering.Pixel_Value := Pdflib.Rendering.Pixel (Surface, X, 200 - Y);
      begin
         return (if P.R < 60 and then P.G < 60 and then P.B > 200 then 'b'
                 elsif P.R < 60 and then P.G > 200 and then P.B < 60 then 'g'
                 elsif P.R > 200 and then P.G > 200 and then P.B > 200 then 'w' else '?');
      end;
   end Colour_At;
begin
   Ada.Directories.Create_Directory (Folder);
   Write (Source, Square);
   Inputs.Append (Source);
   Assert (Annotations_Of (Source) = 2, "the source's annotations");
   Assert (String'[Colour_At (Source, 70, 70), Colour_At (Source, 140, 60)] = "ww", "the source's page alone is white");
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 6,
           "a flattened copy saved" & Stage'Image & Index'Image);
   declare
      Copy : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Target));
   begin
      Assert (Annotations_Of (Target) = 0, "the copy has no annotations");
      Assert (Ada.Strings.Fixed.Index (Copy, "/AcroForm") = 0, "the copy has no form");
      Assert (String'[Colour_At (Target, 70, 70), Colour_At (Target, 140, 60)] = "bg",
              "the square and the field drawn into the page: "
              & String'[Colour_At (Target, 70, 70), Colour_At (Target, 140, 60)]);
   end;
   Assert (Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Source)) = [for B of Square => Character'Val (B)],
           "the source is unchanged");
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Flatten_Check;
