with Interfaces;
with Ada.Strings.Wide_Wide_Unbounded;
with Imagelib;
with Imagelib.Encoding;
with Pdflib.Annotations;
with Pdflib.Diagnostics;
with Pdflib.Display_Lists;
with Pdflib.Documents;
with Pdflib.Geometry;
with Pdflib.Limits;
with Pdflib.Rendering;
with Viewer_Signature_Picture;

separate (Desktop_Checks)
procedure Signature_Picture_Check is
   use type Guikit.Draw.Accessibility_Role;
   use type Pdflib.Annotations.Annotation_Kind;
   use type Interfaces.Unsigned_8;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/signature-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/letter.pdf";
   Picture : constant String := Folder & "/signature.png";
   Missing : constant String := Folder & "/none.png";
   Target : constant String := Folder & "/signed.pdf";
   Again : constant String := Folder & "/again.pdf";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage, Typed_Count, Erased : Natural := 0;
   Shown : Boolean;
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
   --  The page's node, or 0 while it is not shown.
   function Canvas return Natural is
   begin
      for I in 1 .. Tree.Last_Index loop
         if Tree (I).Role = Guikit.Draw.Role_Document then
            return I;
         end if;
      end loop;
      return 0;
   end Canvas;
   --  A press or release at the page's middle, once the page is shown.
   procedure Point (Kind : Viewer_Desktop.Pointer_Action; Send : out Viewer_Desktop.Input) is
      C : constant Natural := Canvas;
   begin
      Send := (others => <>);
      if C > 0 then
         Send := (Pointer => Kind, X => Tree (C).X + Tree (C).Width / 2, Y => Tree (C).Y + Tree (C).Height / 2,
                  others => <>);
         Stage := Stage + 1;
      end if;
   end Point;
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
   --  The signature picture asked for, a path with no file refused and erased, the picture given; a click on the
   --  page places it, then the copy is saved. With the picture's file gone, the next copy is refused.
   procedure Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 1 => Run ("sign_with_picture", Send, 2);
         when 2 =>
            if Shows (Text ("signature_path_hint")) then
               Stage := 3;
            end if;
         when 3 => Type_In (Missing, Send, 4);
         when 4 =>
            Send.Key := K.Enter;
            Stage := 5;
         when 5 =>
            if Shows (Text ("stamp_picture_missing")) then
               Stage := 6;
            end if;
         when 6 =>
            Send.Key := K.Backspace;
            Erased := Erased + 1;
            if Erased = Missing'Length then
               Stage := 7;
            end if;
         when 7 => Type_In (Picture, Send, 8);
         when 8 =>
            Send.Key := K.Enter;
            Stage := 9;
         when 9 =>
            if Shows (Text ("signature_place_hint")) and then Canvas > 0
              and then Viewer_Signature_Picture."=" (Viewer_Signature_Picture.Poll, Viewer_Signature_Picture.Ready)
            then
               Point (Viewer_Desktop.Down, Send);
            end if;
         when 10 => Point (Viewer_Desktop.Up, Send);
         when 11 =>
            if Shows (Text ("signature_placed")) and then Shows (Text ("picture")) then
               Send.Key := K.Escape;
               Stage := 12;
            end if;
         when 12 => Run ("export_pdf", Send, 13);
         when 13 => Type_In (Target, Send, 14);
         when 14 =>
            Send.Key := K.Enter;
            Stage := 15;
         when 15 =>
            if Shows (Text ("exported")) then
               Ada.Directories.Delete_File (Picture);
               Stage := 16;
            end if;
         when 16 => Run ("export_pdf", Send, 17);
         when 17 => Type_In (Again, Send, 18);
         when 18 =>
            Send.Key := K.Enter;
            Stage := 19;
         when 19 =>
            if Shows (Text ("signature_missing")) then
               Send.Stop := True;
               Stage := 20;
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
      Assert (Index < 3_000, "bounded signature check" & Stage'Image);
      if Stage = 0 then
         if Index > 30 and then Shows (Text ("page") & " 1 / 1") then
            Stage := 1;
         end if;
      else
         Steps (Send);
      end if;
   end Inspect;
begin
   Ada.Directories.Create_Directory (Folder);
   W.Header;
   W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
   W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
   W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 400] >>");
   W.Classic_Xref ("<< /Size 4 /Root 1 0 R >>");
   declare
      use Ada.Streams.Stream_IO;
      Output : File_Type;
      --  20 by 10: its left half opaque red, its right half transparent.
      Red : Imagelib.Image := Imagelib.Blank (20, 10);
   begin
      Create (Output, Out_File, Source);
      Pdflib.Byte_Array'Write (Stream (Output), Pdflib.Testing.Writer.Bytes (W));
      Close (Output);
      for Y in 0 .. 9 loop
         for X in 0 .. 9 loop
            Red.Pixels.Replace_Element (4 * (Y * 20 + X), 255);
            Red.Pixels.Replace_Element (4 * (Y * 20 + X) + 3, 255);
         end loop;
      end loop;
      Create (Output, Out_File, Picture);
      Imagelib.Byte_Array'Write (Stream (Output), Imagelib.Encoding.To_PNG (Red));
      Close (Output);
   end;
   Inputs.Append (Source);
   Shown := Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                 Observe_Tree => Capture'Access);
   Assert (Shown and then Stage = 20, "a signature placed, saved, and refused once its picture is gone" & Stage'Image);
   Assert (not Ada.Directories.Exists (Again), "no copy without the signature's picture");
   declare
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Annotations.Annotation_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Target));
      Page : Pdflib.Display_Lists.Display_List;
      Surface : Pdflib.Rendering.Surface;
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "copy opens " & Result'Image);
      Pdflib.Annotations.Get_Annotations (Doc, 1, List, Messages, Result);
      Assert (List.Length = 1 and then List.Element (1).Kind = Pdflib.Annotations.Stamp
              and then Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (List.Element (1).Contents.Text)
                       = "Signature",
              "the signature as a stamp described as one" & List.Length'Image);
      declare
         R : constant Pdflib.Geometry.Rectangle := List.Element (1).Rect;
         Width : constant Long_Float := R.Upper_Right.X - R.Lower_Left.X;
         Height : constant Long_Float := R.Upper_Right.Y - R.Lower_Left.Y;
      begin
         Assert (abs (Width - 150.0) < 1.0 and then abs (Height - 75.0) < 1.0
                 and then abs ((R.Lower_Left.X + R.Upper_Right.X) / 2.0 - 200.0) < 40.0,
                 "150 by 75 points, at the page's middle:" & Width'Image & Height'Image);
         Pdflib.Display_Lists.Build (Page, Doc, 1, Messages, Result);
         Pdflib.Rendering.Render (Page, 72.0, Surface, Messages, Result);
         declare
            function At_Point (X, Y : Long_Float) return Pdflib.Rendering.Pixel_Value is
              (Pdflib.Rendering.Pixel (Surface, Natural (X), Surface.Height - 1 - Natural (Y)));
            Left : constant Pdflib.Rendering.Pixel_Value :=
              At_Point (R.Lower_Left.X + Width / 4.0, R.Lower_Left.Y + Height / 2.0);
            Right : constant Pdflib.Rendering.Pixel_Value :=
              At_Point (R.Lower_Left.X + 3.0 * Width / 4.0, R.Lower_Left.Y + Height / 2.0);
         begin
            Assert (Left.R > 200 and then Left.G < 60 and then Right.G > 200,
                    "red on the left, the page through the transparent right:" & Left.G'Image & Right.G'Image);
         end;
      end;
   end;
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Signature_Picture_Check;
