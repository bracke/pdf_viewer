with Ada.Strings.Fixed;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Ada.Strings.Wide_Wide_Unbounded;
with Pdflib.Diagnostics;
with Pdflib.Documents;
with Pdflib.Limits;
with Pdflib.Navigation;
with Pdflib.Pages;

separate (Desktop_Checks)
procedure Crop_Outline_Check is
   use type Guikit.Draw.Accessibility_Role;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/crop-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/outlined.pdf";
   Target : constant String := Folder & "/cropped.pdf";
   Plain : constant String := Folder & "/plain.pdf";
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
   --  A press or release at DX, DY from the page's middle.
   procedure Point (Kind : Viewer_Desktop.Pointer_Action; DX, DY : Integer; Shift : Boolean;
                    Send : out Viewer_Desktop.Input) is
   begin
      Send := (Pointer => Kind, X => Tree (Canvas).X + Tree (Canvas).Width / 2 + DX,
               Y => Tree (Canvas).Y + Tree (Canvas).Height / 2 + DY, Shift => Shift, others => <>);
      Stage := Stage + 1;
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
   procedure Clear_Field (Send : in out Viewer_Desktop.Input; Next : Natural) is
   begin
      Send.Key := K.Backspace;
      Typed_Count := Typed_Count + 1;
      if Typed_Count = 12 then
         Typed_Count := 0;
         Stage := Next;
      end if;
   end Clear_Field;
   --  Delete in the thumbnails leaves page 1 out, and it is turned, as its thumbnail says; then the outline is
   --  shown.
   procedure Thumb_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 44 =>
            Send.Key := K.Delete;
            Stage := 45;
         when 45 =>
            if Shows (Text ("page_left_out")) and then Shows (Text ("left_out")) then
               Stage := 46;
            end if;
         when 46 => Run ("turn_page_in_copies", Send, 47);
         when 47 =>
            if Shows (Text ("left_out") & " " & Text ("turned") & " 90") then
               Stage := 48;
            end if;
         when others => Run ("show_outline", Send, 9);
      end case;
   end Thumb_Steps;
   --  Two corners around the page's middle, the second with Shift: every page is cropped. Then page 1 is left
   --  out from the thumbnails.
   procedure Crop_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 1 => Run ("crop_pages", Send, 2);
         when 2 => Point (Viewer_Desktop.Down, -40, -30, False, Send);
         when 3 => Point (Viewer_Desktop.Up, -40, -30, False, Send);
         when 4 =>
            if Shows (Text ("crop_next")) then
               Point (Viewer_Desktop.Down, 40, 30, True, Send);
            end if;
         when 5 => Point (Viewer_Desktop.Up, 40, 30, True, Send);
         when 6 =>
            if Shows (Text ("pages_cropped")) then
               Run ("crop_pages", Send, 7);
            end if;
         when 7 =>
            Send.Key := K.B;
            Stage := 8;
         when 8 => Run ("show_thumbnails", Send, 44);
         when 44 .. 48 => Thumb_Steps (Send);
         when others => null;
      end case;
   end Crop_Steps;
   --  An entry for page 1 added as "Intro" and renamed "Start".
   --  From stage First: wait for the title dialog, clear it, type Value and press Enter.
   procedure Enter_Title (Value : String; First : Natural; Send : in out Viewer_Desktop.Input) is
   begin
      case Stage - First is
         when 0 =>
            if Shows (Text ("outline_title")) then
               Stage := First + 1;
            end if;
         when 1 => Clear_Field (Send, First + 2);
         when 2 => Type_In (Value, Send, First + 3);
         when others =>
            Send.Key := K.Enter;
            Stage := First + 4;
      end case;
   end Enter_Title;
   procedure Title_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 11 .. 14 => Enter_Title ("Intro", 11, Send);
         when 15 =>
            if Shows (Text ("outline_entry_added")) and then Shows ("Intro") then
               Stage := 42;
            end if;
         when 42 => Run ("rename_outline_entry", Send, 16);
         when 16 .. 19 => Enter_Title ("Start", 16, Send);
         when others => null;
      end case;
   end Title_Steps;
   --  "One" removed, an entry for page 1 added and renamed "Start".
   procedure Outline_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 9 =>
            if Shows ("Two") and then Shows ("One") then
               Stage := 40;
            end if;
         when 40 => Run ("remove_outline_entry", Send, 10);
         when 10 =>
            if Shows (Text ("outline_entry_removed")) and then not Shows ("One") then
               Stage := 41;
            end if;
         when 41 => Run ("add_outline_entry", Send, 11);
         when 11 .. 19 | 42 => Title_Steps (Send);
         when others => null;
      end case;
   end Outline_Steps;
   --  On page 2, "Start" is chosen and pointed at it.
   procedure Point_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 70 =>
            Send.Key := K.Page_Down;
            Stage := 71;
         when 71 =>
            if Shows (Text ("page") & " 2 / 3") and then Shows ("Start") then
               Send.Key := K.Down;
               Stage := 72;
            end if;
         when 72 => Run ("point_outline_entry", Send, 73);
         when others =>
            if Shows (Text ("outline_entry_pointed")) then
               Stage := 43;
            end if;
      end case;
   end Point_Steps;
   --  Stage Next once the tab showing Wanted is current; else the next tab, trying again at this stage.
   procedure To_Tab (Wanted : String; Next : Natural; Send : in out Viewer_Desktop.Input) is
   begin
      if Shows (Wanted) then
         Index := 0;
         Stage := Next;
      else
         Run ("next_tab", Send, Stage + 1);
      end if;
   end To_Tab;
   --  The cropped document merged in, its pages proposed, and the new PDF written.
   procedure Merge_In (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 103 => Run ("merge_pdf", Send, 104);
         when 104 => Type_In (Source, Send, 105);
         when 105 | 107 =>
            if Stage = 105 or else Shows (Text ("merge_pages_hint")) then
               Send.Key := K.Enter;
               Stage := Stage + 1;
            end if;
         when 106 => Stage := 107;
         when 108 => Type_In (Merged, Send, 109);
         when 109 =>
            Send.Key := K.Enter;
            Stage := 110;
         when 110 =>
            if Shows (Text ("exported")) and then Ada.Directories.Exists (Merged) then
               Stage := 111;
            end if;
         when others => null;
      end case;
   end Merge_In;
   --  In the plain document's tab, the cropped one, open in the other tab, is merged in: its pages keep their
   --  crops. Back in its tab, they are removed.
   procedure Merge_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 100 =>
            if Index > 30 and then Shows ("plain.pdf") and then Shows ("outlined.pdf") then
               Stage := 120;
            end if;
         --  The cropped document's tab shown first, so it has taken its crops from its state.
         when 120 => To_Tab (" / 3", 122, Send);
         when 122 =>
            if Index > 20 then
               Stage := 101;
            end if;
         when 101 => To_Tab (" 1 / 1", 103, Send);
         when 111 => To_Tab (" / 3", 113, Send);
         when 102 | 112 | 121 => Stage := Stage - 1;
         when 103 .. 110 => Merge_In (Send);
         when others => null;
      end case;
   end Merge_Steps;
   --  The new PDF's path typed, and the viewer stopped once it is written.
   procedure Path_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 25 => Type_In (Target, Send, 26);
         when 26 =>
            Send.Key := K.Enter;
            Stage := 27;
         when others =>
            if Shows (Text ("exported")) and then Ada.Directories.Exists (Target) then
               Send.Stop := True;
               Stage := 28;
            end if;
      end case;
   end Path_Steps;
   --  The proposed pages, 2 and 3 since page 1 is left out, saved as a new PDF.
   procedure Save_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 20 =>
            if Shows (Text ("outline_entry_renamed")) and then Shows ("Start") then
               Stage := 70;
            end if;
         when 43 => Run ("arrange_pages", Send, 21);
         when 21 =>
            if Shows (Text ("pages_hint")) then
               Stage := 24;
            end if;
         when 24 =>
            Send.Key := K.Enter;
            Stage := 25;
         when 25 .. 27 => Path_Steps (Send);
         when others => null;
      end case;
   end Save_Steps;
   --  A note added and saved into the PDF with "Save marks into this PDF", confirmed the first time.
   procedure Note_And_Save (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 51 =>
            Send.Key := K.N;
            Send.Primary := True;
            Stage := 56;
         when 56 =>
            Send.Character_Input := 'x';
            Stage := 57;
         when 57 =>
            Send.Key := K.Enter;
            Stage := 58;
         when 58 => Run ("save_in_place", Send, 52);
         when 52 =>
            if Shows (Text ("save_in_place_hint")) then
               Send.Key := K.Enter;
               Stage := 53;
            end if;
         when others =>
            if Shows (Text ("saved_in_place")) then
               Index := 0;
               Stage := 54;
            end if;
      end case;
   end Note_And_Save;
   --  The file reopened with its crops, and a note saved into it: the reopened file keeps the crops.
   procedure Reopen_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 50 | 60 =>
            if Index > 30 and then Shows (" / 3") then
               Stage := Stage + 1;
            end if;
         when 51 .. 53 | 56 .. 58 => Note_And_Save (Send);
         when 54 =>
            if Index > 60 and then Shows (" / 3") then
               Send.Stop := True;
               Stage := 55;
            end if;
         when 61 => Run ("remove_crops", Send, 62);
         when 62 =>
            if Shows (Text ("crops_removed")) then
               Send.Stop := True;
               Stage := 63;
            end if;
         when others => null;
      end case;
   end Reopen_Steps;
   procedure Inspect
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded crop and outline check" & Stage'Image);
      if Stage = 0 then
         if Index > 30 and then Shows (Text ("page") & " 1 / 3") then
            Stage := 1;
         end if;
      elsif Stage < 9 or else Stage in 44 .. 48 then
         Crop_Steps (Send);
      elsif Stage in 70 .. 73 then
         Point_Steps (Send);
      elsif Stage = 113 then
         Run ("remove_crops", Send, 62);
      elsif Stage in 100 .. 122 then
         Merge_Steps (Send);
      elsif Stage >= 50 then
         Reopen_Steps (Send);
      elsif Stage < 20 or else Stage in 40 .. 42 then
         Outline_Steps (Send);
      else
         Save_Steps (Send);
      end if;
   end Inspect;
   --  A plain document of Count pages of 200 by 200.
   procedure Write_PDF (Path : String; Count : Positive) is
      use Ada.Streams.Stream_IO;
      W : Pdflib.Testing.Writer.Writer;
      Kids : Ada.Strings.Unbounded.Unbounded_String;
      Output : File_Type;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      for I in 1 .. Count loop
         Ada.Strings.Unbounded.Append (Kids, Natural'Image (2 + I) & " 0 R");
      end loop;
      W.Object (2, "<< /Type /Pages /Kids [" & Ada.Strings.Unbounded.To_String (Kids) & " ] /Count" & Count'Image
                & " /MediaBox [0 0 200 200] /Resources << >> >>");
      for I in 1 .. Count loop
         W.Object (2 + I, "<< /Type /Page /Parent 2 0 R >>");
      end loop;
      W.Classic_Xref ("<< /Size" & Natural'Image (3 + Count) & " /Root 1 0 R >>");
      Create (Output, Out_File, Path);
      Pdflib.Byte_Array'Write (Stream (Output), Pdflib.Testing.Writer.Bytes (W));
      Close (Output);
   end Write_PDF;
   procedure Write_Source is
      use Ada.Streams.Stream_IO;
      W : Pdflib.Testing.Writer.Writer;
      Output : File_Type;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R /Outlines 10 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R 4 0 R 5 0 R] /Count 3 /MediaBox [0 0 200 200] /Resources << >> >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R >>");
      W.Object (4, "<< /Type /Page /Parent 2 0 R >>");
      W.Object (5, "<< /Type /Page /Parent 2 0 R >>");
      W.Object (10, "<< /Type /Outlines /First 11 0 R /Last 12 0 R /Count 2 >>");
      W.Object (11, "<< /Title (One) /Parent 10 0 R /Next 12 0 R /Dest [3 0 R /Fit] >>");
      W.Object (12, "<< /Title (Two) /Parent 10 0 R /Prev 11 0 R /Dest [4 0 R /Fit] >>");
      W.Classic_Xref ("<< /Size 13 /Root 1 0 R >>");
      Create (Output, Out_File, Source);
      Pdflib.Byte_Array'Write (Stream (Output), Pdflib.Testing.Writer.Bytes (W));
      Close (Output);
   end Write_Source;
   --  Each page of the merged PDF, " cropped" when it is cropped to the 4:3 box drawn.
   function Merged_Seen return String is
      Doc : Pdflib.Documents.Document;
      Page : Pdflib.Pages.Page_Descriptor;
      Result : Pdflib.Status;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Merged));
      Text_Seen : Ada.Strings.Unbounded.Unbounded_String;
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "the merged PDF opens " & Result'Image);
      for I in 1 .. Pdflib.Pages.Count (Doc) loop
         Pdflib.Pages.Get (Doc, I, Page, Result);
         Ada.Strings.Unbounded.Append
           (Text_Seen, (if Page.Width < 199.0 and then abs (Page.Width / Page.Height - 4.0 / 3.0) < 0.05
                        then " cropped" else " uncropped"));
      end loop;
      return Ada.Strings.Unbounded.To_String (Text_Seen);
   end Merged_Seen;
   --  The new PDF's pages, all of one size cropped to the 4:3 box drawn, and its outline, as " cropped | Two1".
   function Seen return String is
      Doc : Pdflib.Documents.Document;
      Page : Pdflib.Pages.Page_Descriptor;
      Result : Pdflib.Status;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Target));
      Items : Pdflib.Navigation.Outline_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Text_Seen : Ada.Strings.Unbounded.Unbounded_String;
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "the new PDF opens " & Result'Image);
      Assert (Pdflib.Pages.Count (Doc) = 2, "two pages");
      for I in 1 .. 2 loop
         Pdflib.Pages.Get (Doc, I, Page, Result);
         Ada.Strings.Unbounded.Append
           (Text_Seen, (if Page.Width in 1.0 .. 199.0 and then Page.Height in 1.0 .. 199.0
                          and then abs (Page.Width / Page.Height - 4.0 / 3.0) < 0.05 then " cropped"
                        else " uncropped" & Page.Width'Image & Page.Height'Image));
      end loop;
      Ada.Strings.Unbounded.Append (Text_Seen, " |");
      Pdflib.Navigation.Get_Outline (Doc, Items, Messages, Result);
      for I in 1 .. Items.Length loop
         Ada.Strings.Unbounded.Append
           (Text_Seen, " " & Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode
              (Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (Items.Element (I).Title.Text))
            & Ada.Strings.Fixed.Trim (Natural'Image (Items.Element (I).Target.Destination.Page), Ada.Strings.Left));
      end loop;
      return Ada.Strings.Unbounded.To_String (Text_Seen);
   end Seen;
begin
   Ada.Directories.Create_Directory (Folder);
   Write_Source;
   Inputs.Append (Source);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 28,
           "pages cropped and the outline edited" & Stage'Image);
   Assert (Seen = " cropped cropped | Two1 Start1", "the cropped pages and the edited outline " & Seen);
   Index := 0;
   Stage := 50;
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 55,
           "marks saved into the PDF with crops kept" & Stage'Image);
   Index := 0;
   Stage := 100;
   Write_PDF (Plain, 1);
   Inputs.Append (Plain);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 63,
           "the crops kept with the document after saving into it" & Stage'Image);
   Assert (Merged_Seen = " uncropped cropped cropped cropped", "the merged pages' crops " & Merged_Seen);
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Crop_Outline_Check;
