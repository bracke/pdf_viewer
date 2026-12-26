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
         Send.Key := K.Up;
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
   --  Delete in the thumbnails leaves page 1 out; then the outline is shown.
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
         when 44 .. 46 => Thumb_Steps (Send);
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
               Stage := 43;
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
   --  The file reopened: its crops are back, so they can be removed.
   procedure Reopen_Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 50 =>
            if Index > 30 and then Shows (Text ("page") & " 1 / 3") then
               Stage := 51;
            end if;
         when 51 => Run ("remove_crops", Send, 52);
         when others =>
            if Shows (Text ("crops_removed")) then
               Send.Stop := True;
               Stage := 53;
            end if;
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
      elsif Stage < 9 or else Stage in 44 .. 46 then
         Crop_Steps (Send);
      elsif Stage >= 50 then
         Reopen_Steps (Send);
      elsif Stage < 20 or else Stage in 40 .. 42 then
         Outline_Steps (Send);
      else
         Save_Steps (Send);
      end if;
   end Inspect;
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
   Assert (Seen = " cropped cropped | Two1 Start0", "the cropped pages and the edited outline " & Seen);
   Index := 0;
   Stage := 50;
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 53,
           "the crops kept with the document" & Stage'Image);
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Crop_Outline_Check;
