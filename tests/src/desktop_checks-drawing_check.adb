with Ada.Strings.Fixed;
with Pdflib.Annotations;
with Pdflib.Diagnostics;
with Pdflib.Documents;
with Pdflib.Limits;

separate (Desktop_Checks)
procedure Drawing_Check is
   use type Guikit.Draw.Accessibility_Role;
   use type Pdflib.Annotations.Annotation_Kind;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/draw-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/drawn.pdf";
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
   --  The page fills the middle of the canvas.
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
   function Centre_X return Integer is (Tree (Find_Page).X + Tree (Find_Page).Width / 2);
   function Centre_Y return Integer is (Tree (Find_Page).Y + Tree (Find_Page).Height / 2);
   --  Open the menu, move up through it to Key's command and run it.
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
   procedure Point (Kind : Viewer_Desktop.Pointer_Action; DX, DY : Integer; Send : out Viewer_Desktop.Input) is
   begin
      Send := (Pointer => Kind, X => Centre_X + DX, Y => Centre_Y + DY, others => <>);
      Stage := Stage + 1;
   end Point;
   --  Type Value one character a frame, then press Enter and go to Next.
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
   --  Draw a rectangle, then a text box with its text.
   procedure Draw_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 1 => Run ("draw_rectangle", Send, 2);
         when 2 =>
            Assert (Shows (Text ("draw_hint_rectangle")), "rectangle tool chosen");
            Point (Viewer_Desktop.Down, -60, -60, Send);
         when 3 => Point (Viewer_Desktop.Move, 0, -20, Send);
         when 4 => Point (Viewer_Desktop.Up, 40, -20, Send);
         when 5 =>
            Assert (Shows (Text ("mark_added")), "rectangle kept");
            Stage := 6;
         when 6 => Run ("add_text_box", Send, 7);
         when 7 => Point (Viewer_Desktop.Down, -60, 10, Send);
         when 8 => Point (Viewer_Desktop.Move, 0, 30, Send);
         when 9 => Point (Viewer_Desktop.Up, 60, 40, Send);
         when 10 =>
            Assert (Find (Guikit.Draw.Role_Text_Input, Text ("text_box")) > 0, "text box asks for its text");
            Type_In ("Hi", Send, 11);
         when others => null;
      end case;
   end Draw_Steps;

   --  Change the pen to black, then draw an arrow.
   procedure Arrow_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 11 => Run ("pen_color", Send, 12);
         when 12 =>
            Assert (Shows (Text ("pen_style") & " " & Text ("mark_black") & ", 2 pt"), "black pen");
            Run ("draw_arrow", Send, 13);
         when 13 => Point (Viewer_Desktop.Down, -60, 60, Send);
         when 14 => Point (Viewer_Desktop.Move, 0, 70, Send);
         when 15 => Point (Viewer_Desktop.Up, 50, 70, Send);
         when 16 =>
            Assert (Shows (Text ("mark_added")), "arrow kept");
            Send := (Key => K.U, Primary => True, others => <>);
            Stage := 17;
         when 17 =>
            --  Undo the arrow and the text box, then redo the text box.
            Assert (Shows (Text ("undone")), "arrow undone");
            Send := (Key => K.U, Primary => True, others => <>);
            Stage := 18;
         when others =>
            Send := (Key => K.Y, Primary => True, others => <>);
            Stage := 19;
      end case;
   end Arrow_Steps;
   --  Move the rectangle right, remove the text box and undo the removal.
   procedure Adjust_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 30 =>
            Assert (Shows (Text ("adjust_hint")), "adjusting tool chosen");
            Point (Viewer_Desktop.Down, -10, -40, Send);
         when 31 =>
            Assert (Shows (Text ("adjust_held")), "rectangle held");
            Point (Viewer_Desktop.Move, 20, -40, Send);
         when 32 => Point (Viewer_Desktop.Up, 50, -40, Send);
         when 33 =>
            Assert (Shows (Text ("drawing_changed")), "rectangle moved");
            Point (Viewer_Desktop.Down, -30, 25, Send);
         when 34 => Point (Viewer_Desktop.Up, -30, 25, Send);
         when 35 =>
            Send := (Key => K.Delete, others => <>);
            Stage := 36;
         when 36 =>
            Assert (Shows (Text ("drawing_removed")), "text box removed");
            Send := (Key => K.U, Primary => True, others => <>);
            Stage := 37;
         when others =>
            Assert (Shows (Text ("undone")), "removal undone");
            Run ("browse_marks", Send, 40);
      end case;
   end Adjust_Steps;
   function Rows return Natural is
     ([for N of Tree => (if N.Role = Guikit.Draw.Role_List_Item then 1 else 0)]'Reduce ("+", 0));
   --  Find the text box in the marks list, then draw with the highlighter pen.
   procedure Find_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 40 =>
            Assert (Shows (Text ("edit_hint")) and then Rows = 2, "both drawings listed" & Rows'Image);
            Send := (Key => K.F, Primary => True, others => <>);
            Stage := 41;
         when 41 => Type_In ("HI", Send, 42);
         when 42 =>
            Assert (Shows (Text ("find_marks")) and then Rows = 1 and then Shows ("Hi"), "only the text box found");
            Send.Key := K.Escape;
            Stage := 43;
         when 43 =>
            Assert (Rows = 2, "Esc leaves the find" & Rows'Image);
            Send.Key := K.Escape;
            Stage := 44;
         when 44 => Run ("draw_highlighter", Send, 45);
         when 45 =>
            Assert (Shows (Text ("draw_hint_highlighter")), "highlighter chosen");
            Point (Viewer_Desktop.Down, -80, 120, Send);
         when 46 => Point (Viewer_Desktop.Move, 0, 120, Send);
         when 47 => Point (Viewer_Desktop.Up, 80, 120, Send);
         when others =>
            Assert (Shows (Text ("mark_added")), "highlighter stroke kept");
            Run ("export_pdf", Send, 20);
      end case;
   end Find_Steps;
   procedure Inspect_Drawn
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded drawing check" & Stage'Image);
      case Stage is
         when 0 =>
            if Index > 30 and then Shows (Text ("page") & " 1 / 1") then
               Stage := 1;
            end if;
         when 1 .. 10 => Draw_Steps (Send);
         when 11 .. 18 => Arrow_Steps (Send);
         when 19 =>
            Assert (Shows (Text ("redone")), "text box redone");
            Run ("adjust_drawings", Send, 30);
         when 20 => Type_In (Target, Send, 21);
         when 21 =>
            if Shows (Text ("exported")) then
               Send.Key := K.Escape;
               Stage := 22;
            end if;
         when 22 =>
            Assert (Shows (Text ("draw_off")), "Esc puts the tool down");
            Send.Stop := True;
            Stage := 23;
         when 30 .. 37 => Adjust_Steps (Send);
         when 40 .. 48 => Find_Steps (Send);
         when others => null;
      end case;
   end Inspect_Drawn;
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
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Drawn'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 23,
           "drew and saved" & Stage'Image);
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
      Assert (List.Length = 3 and then List.Element (1).Kind = Pdflib.Annotations.Square
              and then List.Element (2).Kind = Pdflib.Annotations.Free_Text
              and then List.Element (3).Kind = Pdflib.Annotations.Ink,
              "a square, a free text and a highlighter stroke in the copy, the arrow undone" & List.Length'Image);
      Assert (Ada.Strings.Fixed.Index (Data, "/CA 0.5") > 0 and then Ada.Strings.Fixed.Index (Data, "/BS<</W 12") > 0,
              "the stroke is a wide marker");
      Assert (List.Element (1).Rect.Upper_Right.X - List.Element (1).Rect.Lower_Left.X > 20.0,
              "the rectangle's width");
      --  Drawn from 60 pixels left of the page's centre, then moved 60 pixels right.
      Assert (List.Element (1).Rect.Lower_Left.X > 190.0,
              "the rectangle moved" & List.Element (1).Rect.Lower_Left.X'Image);
   end;
   declare
      Store : Viewer_Files.Owner;
      Loaded : Viewer_Settings.Config;
   begin
      Assert (Viewer_Files.Acquire (Store, Folder & "/state") and then Viewer_Settings.Load (Store, Loaded)
              and then Loaded.Pen_Color = 5 and then Loaded.Pen_Width = 2, "the black pen is remembered");
   end;
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Drawing_Check;
