with Pdflib.Annotations;
with Pdflib.Diagnostics;
with Pdflib.Documents;
with Pdflib.Limits;

separate (Desktop_Checks)
procedure Continuous_Drawing_Check is
   use type Guikit.Draw.Accessibility_Role;
   use type Pdflib.Annotations.Annotation_Kind;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/pages-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/strip.pdf";
   Target : constant String := Folder & "/copy.pdf";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage, Typed : Natural := 0;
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
   --  The canvas's node, named for the current page.
   function First_Page return Positive is
   begin
      for I in 1 .. Tree.Last_Index loop
         if Tree (I).Role = Guikit.Draw.Role_Document then
            return I;
         end if;
      end loop;
      Assert (False, "page node");
      return 1;
   end First_Page;
   --  A point on the second page. The canvas is 1024 pixels wide, so the 400 by 100 point pages fit its
   --  width at about 250 pixels high, and the second starts some 270 pixels below the canvas's top.
   procedure Point (Kind : Viewer_Desktop.Pointer_Action; DX, DY : Integer; Send : out Viewer_Desktop.Input) is
   begin
      Assert (Tree (First_Page).Width = 1024, "canvas width" & Tree (First_Page).Width'Image);
      Send := (Pointer => Kind, X => Tree (First_Page).X + 100 + DX, Y => Tree (First_Page).Y + 300 + DY,
               others => <>);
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
   procedure Type_In (Value : String; Send : in out Viewer_Desktop.Input; Next : Natural) is
   begin
      if Typed < Value'Length then
         Typed := Typed + 1;
         Send.Character_Input := Wide_Wide_Character'Val (Character'Pos (Value (Value'First + Typed - 1)));
      else
         Send.Key := K.Enter;
         Typed := 0;
         Stage := Next;
      end if;
   end Type_In;
   --  Draw a rectangle on the second page, then wait for the page to show again.
   procedure Draw_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 3 => Run ("draw_rectangle", Send, 4);
         when 4 => Point (Viewer_Desktop.Down, 40, 20, Send);
         when 5 => Point (Viewer_Desktop.Move, 80, 40, Send);
         when 6 => Point (Viewer_Desktop.Up, 140, 60, Send);
         when 7 =>
            Assert (Shows (Text ("mark_added")), "rectangle on the second page kept");
            Stage := 11;
         when others =>
            --  The page node comes back once the page is drawn again.
            if (for some N of Tree => N.Role = Guikit.Draw.Role_Document) then
               Assert (Shows (Text ("page") & " 1 / 2"), "the first page stays current");
               Stage := 12;
            end if;
      end case;
   end Draw_Steps;
   procedure Inspect
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded continuous drawing check" & Stage'Image);
      case Stage is
         when 0 =>
            if Index > 30 and then Shows (Text ("page") & " 1 / 2") then
               Stage := 1;
            end if;
         --  Single, then facing pages, then continuous.
         when 1 => Run ("switch_mode", Send, 2);
         when 2 => Run ("switch_mode", Send, 3);
         when 3 .. 7 | 11 => Draw_Steps (Send);
         when 12 => Run ("export_pdf", Send, 8);
         when 8 => Type_In (Target, Send, 9);
         when 9 =>
            if Shows (Text ("exported")) then
               Send.Stop := True;
               Stage := 10;
            end if;
         when others => null;
      end case;
   end Inspect;
begin
   Ada.Directories.Create_Directory (Folder);
   W.Header;
   W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
   W.Object (2, "<< /Type /Pages /Kids [3 0 R 5 0 R] /Count 2 >>");
   W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 100] /Resources << >> /Contents 4 0 R >>");
   W.Stream (4, "", "");
   W.Object (5, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 100] /Resources << >> /Contents 4 0 R >>");
   W.Classic_Xref ("<< /Size 6 /Root 1 0 R >>");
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
                                Observe_Tree => Capture'Access) and then Stage = 10,
           "drew on the second page" & Stage'Image);
   declare
      Doc : Pdflib.Documents.Document;
      First, Second : Pdflib.Annotations.Annotation_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Target));
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "copy opens " & Result'Image);
      Pdflib.Annotations.Get_Annotations (Doc, 1, First, Messages, Result);
      Pdflib.Annotations.Get_Annotations (Doc, 2, Second, Messages, Result);
      Assert (First.Length = 0 and then Second.Length = 1 and then Second.Element (1).Kind = Pdflib.Annotations.Square,
              "the rectangle is on the second page" & First.Length'Image & Second.Length'Image);
   end;
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Continuous_Drawing_Check;
