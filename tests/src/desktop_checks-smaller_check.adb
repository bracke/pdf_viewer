with Ada.Strings.Fixed;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Pdflib.Diagnostics;
with Pdflib.Display_Lists;
with Pdflib.Documents;
with Pdflib.Limits;
with Pdflib.Text;

separate (Desktop_Checks)
procedure Smaller_Check is
   use type Guikit.Draw.Accessibility_Role;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/smaller-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/letters.pdf";
   Target : constant String := Folder & "/smaller.pdf";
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
   --  The smaller copy saved.
   procedure Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 1 => Run ("save_smaller", Send, 2);
         when 2 =>
            if Shows (Text ("smaller_hint")) then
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
      Assert (Index < 3_000, "bounded smaller copy check" & Stage'Image);
      if Stage = 0 then
         if Index > 30 and then Shows (Text ("page") & " 1 / 1") then
            Stage := 1;
         end if;
      else
         Steps (Send);
      end if;
   end Inspect;
   --  One page of 200 by 200 showing AAAABBBB in the viewer's own TrueType font, embedded uncompressed, and a
   --  300 by 300 picture drawn over 50 by 50 points, at 432 pixels per inch, its samples uncompressed too.
   Font_Data : constant String :=
     Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Root & "share/fonts/DejaVuSans.ttf"));
   function Letters return Pdflib.Byte_Array is
      W : Pdflib.Testing.Writer.Writer;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Contents 4 0 R"
                & " /Resources << /Font << /F1 5 0 R >> /XObject << /Im1 8 0 R >> >> >>");
      W.Stream (4, "", "BT /F1 20 Tf 45 100 Td (AAAABBBB) Tj ET q 50 0 0 50 20 20 cm /Im1 Do Q");
      W.Object (5, "<< /Type /Font /Subtype /TrueType /BaseFont /DejaVuSans /FirstChar 65 /LastChar 66"
                & " /Widths [684 686] /Encoding /WinAnsiEncoding /FontDescriptor 6 0 R >>");
      W.Object (6, "<< /Type /FontDescriptor /FontName /DejaVuSans /Flags 32 /FontBBox [-1021 -463 1793 1232]"
                & " /ItalicAngle 0 /Ascent 928 /Descent -236 /CapHeight 729 /StemV 80 /FontFile2 7 0 R >>");
      W.Stream (7, "/Length1" & Font_Data'Length'Image, Font_Data);
      W.Stream (8, "/Type /XObject /Subtype /Image /Width 300 /Height 300 /ColorSpace /DeviceRGB"
                & " /BitsPerComponent 8",
                [for K in 1 .. 300 * 300 * 3 =>
                   Character'Val ((case (K - 1) mod 3 is when 0 => ((K - 1) / 3) mod 300 * 255 / 299,
                                                         when 1 => ((K - 1) / 3) / 300 * 255 / 299,
                                                         when others => 128))]);
      W.Classic_Xref ("<< /Size 9 /Root 1 0 R >>");
      return W.Bytes;
   end Letters;
   procedure Write (Path : String; Data : Pdflib.Byte_Array) is
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Path);
      Pdflib.Byte_Array'Write (Stream (Output), Data);
      Close (Output);
   end Write;
   --  The text of the only page of the PDF at Path.
   function Text_Of (Path : String) return String is
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Display_Lists.Display_List;
      Extracted : Pdflib.Text.Extracted_Text;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Path));
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "opens " & Path & " " & Result'Image);
      Pdflib.Display_Lists.Build (List, Doc, 1, Messages, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success), "builds " & Path & " " & Result'Image);
      Pdflib.Text.Extract (List, Extracted, Messages, Result);
      return Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Pdflib.Text.Text (Extracted));
   end Text_Of;
begin
   Ada.Directories.Create_Directory (Folder);
   Write (Source, Letters);
   Inputs.Append (Source);
   Assert (Text_Of (Source) = "AAAABBBB", "the source's letters " & Text_Of (Source));
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 6,
           "a smaller copy saved" & Stage'Image & Index'Image);
   declare
      Copy : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Target));
   begin
      Assert (Copy'Length < Letters'Length / 2, "the copy is smaller:" & Copy'Length'Image & " of"
              & Letters'Length'Image);
      Assert (Ada.Strings.Fixed.Index (Copy, "/Width 104") > 0, "the picture is scaled to 150 pixels per inch");
      Assert (Text_Of (Target) = "AAAABBBB", "the copy's letters " & Text_Of (Target));
   end;
   Assert (Text_Of (Source) = "AAAABBBB"
           and then Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Source)) =
             [for B of Letters => Character'Val (B)],
           "the source is unchanged");
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Smaller_Check;
