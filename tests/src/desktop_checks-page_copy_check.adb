with Pdflib.Documents;
with Pdflib.Limits;
with Pdflib.Pages;

separate (Desktop_Checks)
procedure Page_Copy_Check is
   use type Guikit.Draw.Accessibility_Role;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/pages-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/three.pdf";
   Other : constant String := Folder & "/wide.pdf";
   Arranged : constant String := Folder & "/arranged.pdf";
   Every : constant String := Folder & "/every.pdf";
   Merged : constant String := Folder & "/merged.pdf";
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
   --  Types Value one character a frame, then goes on to Next.
   procedure Type_In (Value : String; Send : in out Viewer_Desktop.Input; Next : Natural) is
   begin
      Send.Character_Input := Wide_Wide_Character'Val (Character'Pos (Value (Value'First + Typed_Count)));
      Typed_Count := Typed_Count + 1;
      if Typed_Count = Value'Length then
         Typed_Count := 0;
         Stage := Next;
      end if;
   end Type_In;
   --  Clears the field with backspaces, then goes on to Next.
   procedure Clear_Field (Send : in out Viewer_Desktop.Input; Next : Natural) is
   begin
      Send.Key := K.Backspace;
      Typed_Count := Typed_Count + 1;
      if Typed_Count = 12 then
         Typed_Count := 0;
         Stage := Next;
      end if;
   end Clear_Field;
   --  Opens the sidebar (B) on its thumbnails and drags the first page's onto the third place.
   procedure Drag_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 40 =>
            Send.Key := K.B;
            Stage := 41;
         when 41 =>
            if Shows (Text ("thumbnails")) then
               Send := (Pointer => Viewer_Desktop.Down, X => 60, Y => 150, others => <>);
               Stage := 42;
            end if;
         when 42 =>
            Send := (Pointer => Viewer_Desktop.Move, X => 60, Y => 400, others => <>);
            Stage := 43;
         when 43 =>
            Send := (Pointer => Viewer_Desktop.Up, X => 60, Y => 400, others => <>);
            Stage := 44;
         when 44 =>
            if Shows (Text ("pages_moved")) then
               Run ("arrange_pages", Send, 20);
            end if;
         when others => null;
      end case;
   end Drag_Steps;
   --  The proposed list of the dragged order, saved as it is.
   procedure Every_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 20 =>
            if Shows (Text ("pages_hint")) then
               Send.Key := K.Enter;
               Stage := 21;
            end if;
         when 21 => Type_In (Every, Send, 22);
         when 22 =>
            Send.Key := K.Enter;
            Stage := 23;
         when 23 =>
            if Shows (Text ("exported")) and then Ada.Directories.Exists (Every) then
               Stage := 24;
            end if;
         when others => null;
      end case;
   end Every_Steps;
   --  Pages 3 and 1, typed over the proposed list.
   procedure Reorder_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 2 =>
            if Shows (Text ("pages_hint")) then
               Stage := 3;
            end if;
         when 3 => Clear_Field (Send, 5);
         when 5 => Type_In ("3,1", Send, 6);
         when 6 =>
            Send.Key := K.Enter;
            Stage := 7;
         when 7 => Type_In (Arranged, Send, 8);
         when 8 =>
            Send.Key := K.Enter;
            Stage := 9;
         when 9 =>
            if Shows (Text ("exported")) and then Ada.Directories.Exists (Arranged) then
               Stage := 10;
            end if;
         when others => null;
      end case;
   end Reorder_Steps;
   --  Every page as proposed, then pages 3 and 1.
   procedure Arrange_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 0 =>
            if Index > 30 and then Shows (Text ("page") & " 1 / 3") then
               Stage := 40;
            end if;
         when 40 .. 44 => Drag_Steps (Send);
         when 20 .. 23 => Every_Steps (Send);
         when 24 => Run ("arrange_pages", Send, 2);
         when 2 .. 9 => Reorder_Steps (Send);
         when others => null;
      end case;
   end Arrange_Steps;
   --  The proposed list of a merge replaced by page 1, the other document's page turned, then pages 2 and 3.
   procedure List_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 30 =>
            if Shows (Text ("merge_pages_hint")) then
               Stage := 31;
            end if;
         when 31 => Clear_Field (Send, 32);
         when 32 => Type_In ("1,2:1@90,2-3", Send, 33);
         when 33 =>
            Send.Key := K.Enter;
            Stage := 13;
         when others => null;
      end case;
   end List_Steps;
   --  Page 1, the other document's page turned, then pages 2 and 3.
   procedure Merge_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 10 => Run ("merge_pdf", Send, 11);
         when 11 => Type_In (Other, Send, 12);
         when 12 =>
            Send.Key := K.Enter;
            Stage := 30;
         when 30 .. 33 => List_Steps (Send);
         when 13 => Type_In (Merged, Send, 14);
         when 14 =>
            Send.Key := K.Enter;
            Stage := 15;
         when 15 =>
            if Shows (Text ("exported")) and then Ada.Directories.Exists (Merged) then
               Send.Stop := True;
               Stage := 16;
            end if;
         when others => null;
      end case;
   end Merge_Steps;
   --  Pages 3 and 1 of three, then all three with the wide document appended.
   procedure Inspect
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded page copy check" & Stage'Image);
      if Stage in 10 .. 15 | 30 .. 33 then
         Merge_Steps (Send);
      else
         Arrange_Steps (Send);
      end if;
   end Inspect;
   procedure Write_PDF (Path : String; Widths : String; Count : Positive) is
      use Ada.Streams.Stream_IO;
      W : Pdflib.Testing.Writer.Writer;
      Kids : Ada.Strings.Unbounded.Unbounded_String;
      Output : File_Type;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      for I in 1 .. Count loop
         Ada.Strings.Unbounded.Append (Kids, Positive'Image (2 + I) & " 0 R");
      end loop;
      W.Object (2, "<< /Type /Pages /Kids [" & Ada.Strings.Unbounded.To_String (Kids) & " ] /Count"
                & Count'Image & " >>");
      for I in 1 .. Count loop
         W.Object (2 + I, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 " & Widths (I * 4 - 3 .. I * 4 - 1)
                   & " 100] /Resources << >> >>");
      end loop;
      W.Classic_Xref ("<< /Size" & Positive'Image (3 + Count) & " /Root 1 0 R >>");
      Create (Output, Out_File, Path);
      Pdflib.Byte_Array'Write (Stream (Output), Pdflib.Testing.Writer.Bytes (W));
      Close (Output);
   end Write_PDF;
   --  The page widths of a written PDF, as "100 200".
   function Widths_Of (Path : String) return String is
      Doc : Pdflib.Documents.Document;
      Page : Pdflib.Pages.Page_Descriptor;
      Result : Pdflib.Status;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Path));
      Seen : Ada.Strings.Unbounded.Unbounded_String;
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "the new PDF opens " & Result'Image);
      for I in 1 .. Pdflib.Pages.Count (Doc) loop
         Pdflib.Pages.Get (Doc, I, Page, Result);
         Ada.Strings.Unbounded.Append (Seen, Natural'Image (Natural (Page.Width))
                                       & (if Page.Rotation /= 0 then "r" & Page.Rotation'Image else ""));
      end loop;
      return Ada.Strings.Unbounded.To_String (Seen);
   end Widths_Of;
begin
   Ada.Directories.Create_Directory (Folder);
   Write_PDF (Source, "100 200 300 ", 3);
   Write_PDF (Other, "400 ", 1);
   Inputs.Append (Source);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 16,
           "pages arranged and merged" & Stage'Image);
   Assert (Widths_Of (Every) = " 200 300 100", "the dragged order is proposed " & Widths_Of (Every));
   Assert (Widths_Of (Arranged) = " 300 100", "pages 3 and 1 " & Widths_Of (Arranged));
   --  The wide page, 400 by 100, turned a quarter is 100 wide.
   Assert (Widths_Of (Merged) = " 100 100r 90 200 300", "the wide page inserted and turned " & Widths_Of (Merged));
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Page_Copy_Check;
