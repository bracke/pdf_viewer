with Ada.Strings.Fixed;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Guikit.Shared_Bytes;
with Imagelib;
with Imagelib.Encoding;
with Pdflib.Diagnostics;
with Pdflib.Display_Lists;
with Pdflib.Documents;
with Pdflib.Limits;
with Pdflib.Rendering;
with Pdflib.Text;
with Viewer_Picture_Preview;

separate (Desktop_Checks)
procedure Picture_Check is
   use type Guikit.Draw.Accessibility_Role;
   use type Pdflib.Byte;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/picture-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/letters.pdf";
   Picture : constant String := Folder & "/red.png";
   Missing : constant String := Folder & "/none.png";
   Target : constant String := Folder & "/pictured.pdf";
   One_Page : constant String := Folder & "/one-page.pdf";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage, Typed_Count, Erased : Natural := 0;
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
   --  The page's node, or 0 while it is not shown (the command menu is still closing).
   function Canvas return Natural is
   begin
      for I in 1 .. Tree.Last_Index loop
         if Tree (I).Role = Guikit.Draw.Role_Document then
            return I;
         end if;
      end loop;
      return 0;
   end Canvas;
   --  A press or release at DX, DY from the page's middle, once the page is shown.
   procedure Point
     (Kind : Viewer_Desktop.Pointer_Action; DX, DY : Integer; Send : out Viewer_Desktop.Input;
      Shift : Boolean := False)
   is
      C : constant Natural := Canvas;
   begin
      Send := (others => <>);
      if C > 0 then
         Send := (Pointer => Kind, X => Tree (C).X + Tree (C).Width / 2 + DX,
                  Y => Tree (C).Y + Tree (C).Height / 2 + DY, Shift => Shift, others => <>);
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
   --  Whether the picture is decoded for the page to show it in its box, at the red picture's 20 by 20.
   function Previewed return Boolean is
      Pixels : Guikit.Shared_Bytes.Bytes;
      Wide, High : Natural;
   begin
      if Viewer_Picture_Preview."/=" (Viewer_Picture_Preview.Poll, Viewer_Picture_Preview.Ready) then
         return False;
      end if;
      Viewer_Picture_Preview.Take (Pixels, Wide, High);
      return Wide = 20 and then High = 20 and then Guikit.Shared_Bytes.Length (Pixels) = 4 * 20 * 20
        and then Guikit.Shared_Bytes.Element (Pixels, 1) = 255 and then Guikit.Shared_Bytes.Element (Pixels, 2) = 0;
   end Previewed;
   --  The picture's size as the dialog shows it, "W x H", or empty while it is not shown.
   function Size_Shown return String is
      Opening : constant String := " %, ";
   begin
      for N of Tree loop
         declare
            Name : constant String := Ada.Strings.Unbounded.To_String (N.Name);
            From : constant Natural := Ada.Strings.Fixed.Index (Name, Opening);
            To : constant Natural := Ada.Strings.Fixed.Index (Name, " pt, ");
         begin
            if From > 0 and then To > From then
               return Name (From + Opening'Length .. To - 1);
            end if;
         end;
      end loop;
      return "";
   end Size_Shown;
   Before : Ada.Strings.Unbounded.Unbounded_String;
   --  The box's lower left corner as the dialog shows it, X and Y in points; 0, 0 while it is not shown.
   procedure Corner_Shown (X, Y : out Natural) is
      Opening : constant String := " pt, " & Text ("picture_at") & " ";
   begin
      X := 0;
      Y := 0;
      for N of Tree loop
         declare
            Name : constant String := Ada.Strings.Unbounded.To_String (N.Name);
            From : constant Natural := Ada.Strings.Fixed.Index (Name, Opening);
            To : constant Natural := (if From = 0 then 0 else Ada.Strings.Fixed.Index (Name, ").", From));
            Comma : constant Natural := (if From = 0 then 0 else Ada.Strings.Fixed.Index (Name, ", ", From + 4));
         begin
            if From > 0 and then Comma > From and then To > Comma then
               X := Natural'Value (Name (From + Opening'Length .. Comma - 1));
               Y := Natural'Value (Name (Comma + 2 .. To - 1));
               return;
            end if;
         end;
      end loop;
   end Corner_Shown;
   --  The corner before the keys.
   Start_X, Start_Y : Natural := 0;
   --  Whether the corner shown is 10 points above the first.
   function Moved_Up return Boolean is
      X, Y : Natural;
   begin
      Corner_Shown (X, Y);
      return X = Start_X and then Y = Start_Y + 10;
   end Moved_Up;
   --  The first size, its width given by the number before " x ".
   function Side return Natural is
      Shown : constant String := Ada.Strings.Unbounded.To_String (Before);
   begin
      return Natural'Value (Shown (Shown'First .. Ada.Strings.Fixed.Index (Shown, " x ") - 1));
   end Side;
   --  The first size 20 points wider.
   function Widened return String is
      Shown : constant String := Ada.Strings.Unbounded.To_String (Before);
      Cut : constant Natural := Ada.Strings.Fixed.Index (Shown, " x ");
   begin
      return Ada.Strings.Fixed.Trim (Natural'Image (Side + 20), Ada.Strings.Left) & Shown (Cut .. Shown'Last);
   end Widened;
   --  Whether the preview is faded to half: the red picture's alpha 127.
   function Faded return Boolean is
      Pixels : Guikit.Shared_Bytes.Bytes;
      Wide, High : Natural;
   begin
      Viewer_Picture_Preview.Take (Pixels, Wide, High, 50);
      return Wide = 20 and then Guikit.Shared_Bytes.Element (Pixels, 4) = 127
        and then Guikit.Shared_Bytes.Element (Pixels, 1) = 255;
   end Faded;
   Pressed : Natural := 0;
   --  Key with Alt, and Shift when Wider, Times times, then stage Next.
   procedure Press (Key : K.Key; Wider : Boolean; Times : Positive; Send : in out Viewer_Desktop.Input;
                    Next : Natural) is
   begin
      Send.Key := Key;
      Send.Alt := True;
      Send.Shift := Wider;
      Pressed := Pressed + 1;
      if Pressed = Times then
         Pressed := 0;
         Stage := Next;
      end if;
   end Press;
   --  Placing switched on and off again with Escape, then on: a box too small refused, a box around the page's
   --  middle drawn, a path with no picture refused and erased, the red picture given, and the copy saved.
   procedure Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 1 => Run ("stamp_picture", Send, 2);
         when 2 =>
            if Shows (Text ("stamp_picture_place")) and then Canvas > 0 then
               Send.Key := K.Escape;
               Stage := 3;
            end if;
         when 3 =>
            if Shows (Text ("stamp_picture_off")) then
               Stage := 4;
            end if;
         when 4 => Run ("stamp_picture", Send, 5);
         when 5 =>
            if Shows (Text ("stamp_picture_place")) and then Canvas > 0 then
               Point (Viewer_Desktop.Down, 0, 0, Send);
            end if;
         when 6 => Point (Viewer_Desktop.Up, 0, 0, Send);
         when 7 =>
            if Shows (Text ("crop_next")) then
               Point (Viewer_Desktop.Down, 0, 0, Send);
            end if;
         when 8 => Point (Viewer_Desktop.Up, 0, 0, Send);
         when 9 =>
            if Shows (Text ("picture_too_small")) then
               Point (Viewer_Desktop.Down, -40, -40, Send);
            end if;
         when 10 => Point (Viewer_Desktop.Up, -40, -40, Send);
         when 11 =>
            --  With Shift: the picture goes on every page.
            if Shows (Text ("crop_next")) then
               Point (Viewer_Desktop.Down, 40, 40, Send, Shift => True);
            end if;
         when 12 =>
            --  The press finished the box and opened the picture's dialog, which hides the page.
            if Canvas = 0 then
               Stage := 13;
            else
               Point (Viewer_Desktop.Up, 40, 40, Send, Shift => True);
            end if;
         when 13 =>
            if Shows (Text ("stamp_picture_hint")) then
               Stage := 14;
            end if;
         when 14 => Type_In (Missing, Send, 15);
         when 15 =>
            Send.Key := K.Enter;
            Stage := 16;
         when 16 =>
            if Shows (Text ("stamp_picture_missing")) then
               Stage := 17;
            end if;
         when 17 =>
            Send.Key := K.Backspace;
            Erased := Erased + 1;
            if Erased = Missing'Length then
               Stage := 18;
            end if;
         when 18 => Type_In (Picture, Send, 19);
         when 19 =>
            Send.Key := K.Enter;
            Stage := 20;
         when 20 =>
            if Shows (Text ("stamp_target_hint")) and then Previewed then
               Stage := 21;
            end if;
         when 21 => Type_In (Target, Send, 22);
         when 22 =>
            Send.Key := K.Enter;
            Stage := 23;
         when 23 =>
            --  The copy written, and the preview dropped with its dialog.
            if Shows (Text ("picture_saved")) and then Ada.Directories.Exists (Target)
              and then Viewer_Picture_Preview."=" (Viewer_Picture_Preview.Poll, Viewer_Picture_Preview.Idle)
            then
               Stage := 24;
            end if;
         --  Again without Shift: the picture on the page clicked only.
         when 24 => Run ("stamp_picture", Send, 25);
         when 25 =>
            if Shows (Text ("stamp_picture_place")) and then Canvas > 0 then
               Point (Viewer_Desktop.Down, -40, -40, Send);
            end if;
         when 26 => Point (Viewer_Desktop.Up, -40, -40, Send);
         when 27 =>
            if Shows (Text ("crop_next")) then
               Point (Viewer_Desktop.Down, 40, 40, Send);
            end if;
         when 28 =>
            if Canvas = 0 then
               Stage := 29;
            else
               Point (Viewer_Desktop.Up, 40, 40, Send);
            end if;
         when 29 =>
            if Shows (Text ("stamp_picture_hint")) then
               Stage := 30;
            end if;
         when 30 => Type_In (Picture, Send, 31);
         when 31 =>
            Send.Key := K.Enter;
            Stage := 32;
         when 32 =>
            if Shows (Text ("stamp_target_hint")) and then Previewed and then Size_Shown /= "" then
               Before := Ada.Strings.Unbounded.To_Unbounded_String (Size_Shown);
               Corner_Shown (Start_X, Start_Y);
               Stage := 33;
            end if;
         --  Faded to half, made 20 points wider and moved 10 points up, all shown before the file is asked for.
         when 33 => Press (K.Page_Down, False, 5, Send, 34);
         when 34 => Press (K.Right, True, 4, Send, 35);
         when 35 => Press (K.Up, False, 2, Send, 36);
         when 36 =>
            if Shows (Text ("picture_opacity") & " 50 %") and then Size_Shown = Widened and then Faded and then Moved_Up
            then
               Stage := 37;
            end if;
         when 37 => Type_In (One_Page, Send, 38);
         when 38 =>
            Send.Key := K.Enter;
            Stage := 39;
         when 39 =>
            if Ada.Directories.Exists (One_Page) then
               Send.Stop := True;
               Stage := 40;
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
      Assert (Index < 3_000, "bounded picture check" & Stage'Image);
      if Stage = 0 then
         if Index > 30 and then Shows (Text ("page") & " 1 / 2") then
            Stage := 1;
         end if;
      else
         Steps (Send);
      end if;
   end Inspect;
   --  Two pages of 200 by 200, each showing AAAABBBB in Helvetica on the baseline y 100.
   function Letters return Pdflib.Byte_Array is
      W : Pdflib.Testing.Writer.Writer;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R 6 0 R] /Count 2 >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Contents 4 0 R"
                & " /Resources << /Font << /F1 5 0 R >> >> >>");
      W.Stream (4, "", "BT /F1 20 Tf 45 100 Td (AAAABBBB) Tj ET");
      W.Object (5, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>");
      W.Object (6, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Contents 4 0 R"
                & " /Resources << /Font << /F1 5 0 R >> >> >>");
      W.Classic_Xref ("<< /Size 7 /Root 1 0 R >>");
      return W.Bytes;
   end Letters;
   --  A PNG 20 by 20, red throughout.
   function Red return Pdflib.Byte_Array is
      Image : Imagelib.Image := Imagelib.Blank (20, 20);
   begin
      for P in 0 .. 20 * 20 - 1 loop
         Image.Pixels.Replace_Element (4 * P, 255);
         Image.Pixels.Replace_Element (4 * P + 3, 255);
      end loop;
      declare
         Encoded : constant Imagelib.Byte_Array := Imagelib.Encoding.To_PNG (Image);
      begin
         return [for B of Encoded => Pdflib.Byte (B)];
      end;
   end Red;
   procedure Write (Path : String; Data : Pdflib.Byte_Array) is
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Path);
      Pdflib.Byte_Array'Write (Stream (Output), Data);
      Close (Output);
   end Write;
   procedure Open (Path : String; Doc : in out Pdflib.Documents.Document) is
      Result : Pdflib.Status;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Path));
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "opens " & Path & " " & Result'Image);
      Pdflib.Documents.Set_Standard_Font_Directory (Doc, Root & "share/fonts/urw-base35", Result);
      Assert (Pdflib."=" (Result, Pdflib.Success), "fonts for " & Path & " " & Result'Image);
   end Open;
   --  The text of the only page of the PDF at Path.
   function Text_Of (Path : String) return String is
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Display_Lists.Display_List;
      Extracted : Pdflib.Text.Extracted_Text;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
   begin
      Open (Path, Doc);
      Pdflib.Display_Lists.Build (List, Doc, 1, Messages, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success), "builds " & Path & " " & Result'Image);
      Pdflib.Text.Extract (List, Extracted, Messages, Result);
      return Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Pdflib.Text.Text (Extracted));
   end Text_Of;
   --  Whether the pixel of page Page of the PDF at Path, at X, Y from its lower left corner and 72 DPI, is red.
   function Red_At (Path : String; Page : Positive; X, Y : Natural) return Boolean is
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Display_Lists.Display_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Surface : Pdflib.Rendering.Surface;
   begin
      Open (Path, Doc);
      Pdflib.Display_Lists.Build (List, Doc, Page, Messages, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success), "the copy draws " & Result'Image);
      Pdflib.Rendering.Render (List, 72.0, Surface, Messages, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success), "the copy renders " & Result'Image);
      declare
         P : constant Pdflib.Rendering.Pixel_Value := Pdflib.Rendering.Pixel (Surface, X, 199 - Y);
      begin
         return P.R > 200 and then P.G < 60 and then P.B < 60;
      end;
   end Red_At;
   --  Whether that pixel is red at half opacity over white.
   function Pink_At (Path : String; Page : Positive; X, Y : Natural) return Boolean is
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Display_Lists.Display_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Surface : Pdflib.Rendering.Surface;
   begin
      Open (Path, Doc);
      Pdflib.Display_Lists.Build (List, Doc, Page, Messages, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success), "the copy draws " & Result'Image);
      Pdflib.Rendering.Render (List, 72.0, Surface, Messages, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success), "the copy renders " & Result'Image);
      declare
         P : constant Pdflib.Rendering.Pixel_Value := Pdflib.Rendering.Pixel (Surface, X, 199 - Y);
      begin
         return P.R > 200 and then P.G in 90 .. 170 and then P.B in 90 .. 170;
      end;
   end Pink_At;
   --  The lower left corner of the picture on page 1 of the PDF at Path: the least X and Y, from the lower left
   --  corner at 72 DPI, of a pixel whose green is well below white's.
   procedure Corner (Path : String; X, Y : out Natural) is
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Display_Lists.Display_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Surface : Pdflib.Rendering.Surface;
   begin
      X := 200;
      Y := 200;
      Open (Path, Doc);
      Pdflib.Display_Lists.Build (List, Doc, 1, Messages, Result);
      Pdflib.Rendering.Render (List, 72.0, Surface, Messages, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success), "the copy renders " & Result'Image);
      for Row in 0 .. 199 loop
         for Column in 0 .. 199 loop
            declare
               P : constant Pdflib.Rendering.Pixel_Value := Pdflib.Rendering.Pixel (Surface, Column, 199 - Row);
            begin
               if P.R > 200 and then P.G < 180 and then P.B < 180 then
                  X := Natural'Min (X, Column);
                  Y := Natural'Min (Y, Row);
               end if;
            end;
         end loop;
      end loop;
   end Corner;
begin
   Ada.Directories.Create_Directory (Folder);
   Write (Source, Letters);
   Write (Picture, Red);
   Inputs.Append (Source);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 40,
           "boxes drawn on the page and copies with a picture saved" & Stage'Image & Index'Image);
   --  With Shift the picture covers the box around the middle of both pages; the pages around it are the pages'.
   for Page in 1 .. 2 loop
      Assert (Red_At (Target, Page, 100, 100), "the picture at the middle of page" & Page'Image);
      Assert (not Red_At (Target, Page, 10, 10) and then not Red_At (Target, Page, 190, 190),
              "the corners of page" & Page'Image & " left as they were");
   end loop;
   --  Without it, on the page clicked only, at half opacity: red over white, pink. Its square box was made 20
   --  points wider, which centres the square picture 10 to the right of the box's corner, and moved 10 up.
   declare
      Moved_X, Moved_Y : Natural;
   begin
      Corner (One_Page, Moved_X, Moved_Y);
      Assert (Pink_At (One_Page, 1, Moved_X + 5, Moved_Y + 5)
              and then not Pink_At (One_Page, 2, Moved_X + 5, Moved_Y + 5),
              "the faded picture on the page clicked only");
      Assert (Moved_X in Start_X + 8 .. Start_X + 12 and then Moved_Y in Start_Y + 8 .. Start_Y + 12,
              "the picture where its box was moved:" & Start_X'Image & Start_Y'Image & Moved_X'Image & Moved_Y'Image);
   end;
   Assert (Text_Of (Target) = "AAAABBBB", "the copy keeps the page's text " & Text_Of (Target));
   Assert (Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Source)) = [for B of Letters => Character'Val (B)],
           "the source is unchanged");
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Picture_Check;
