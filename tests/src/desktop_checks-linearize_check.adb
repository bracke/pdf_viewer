with Ada.Strings.Fixed;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Pdflib.Diagnostics;
with Pdflib.Display_Lists;
with Pdflib.Documents;
with Pdflib.Limits;
with Pdflib.Page_Copies;
with Pdflib.Security;
with Pdflib.Text;

separate (Desktop_Checks)
procedure Linearize_Check is
   use type Guikit.Draw.Accessibility_Role;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/linearize-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/letters.pdf";
   Plain_Target : constant String := Folder & "/web.pdf";
   Locked_Source : constant String := Folder & "/locked.pdf";
   Locked_Target : constant String := Folder & "/locked-web.pdf";
   --  The second run copies the protected document.
   Second : Boolean := False;
   function Target return String is (if Second then Locked_Target else Plain_Target);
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
   --  The copy for fast web view saved.
   procedure Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 1 => Run ("save_linearized", Send, 2);
         when 2 =>
            if Shows (Text ("linearized_hint")) then
               Stage := 3;
            end if;
         when 3 => Type_In (Target, Send, 4);
         when 4 =>
            Send.Key := K.Enter;
            Stage := 5;
         when 5 =>
            if Shows (Text ("linearized_saved")) and then Ada.Directories.Exists (Target) then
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
      Assert (Index < 3_000, "bounded fast web view check" & Stage'Image);
      if Stage = 0 then
         if Index > 30 and then Shows (Text ("page") & " 1 / 2") then
            Stage := 1;
         end if;
      else
         Steps (Send);
      end if;
   end Inspect;
   --  Two pages of 200 by 200 that inherit their media box from the page tree and share a Helvetica font: AAAABBBB
   --  on the first, CCCC on the second.
   function Letters return Pdflib.Byte_Array is
      W : Pdflib.Testing.Writer.Writer;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R 6 0 R] /Count 2 /MediaBox [0 0 200 200] >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>");
      W.Stream (4, "", "BT /F1 20 Tf 45 100 Td (AAAABBBB) Tj ET");
      W.Object (5, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>");
      W.Object (6, "<< /Type /Page /Parent 2 0 R /Contents 7 0 R /Resources << /Font << /F1 5 0 R >> >> >>");
      W.Stream (7, "", "BT /F1 20 Tf 45 100 Td (CCCC) Tj ET");
      W.Classic_Xref ("<< /Size 8 /Root 1 0 R >>");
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
   --  The text of page Page of the PDF at Path.
   function Text_Of (Path : String; Page : Positive) return String is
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
      Pdflib.Documents.Set_Standard_Font_Directory (Doc, Root & "share/fonts/urw-base35", Result);
      Pdflib.Display_Lists.Build (List, Doc, Page, Messages, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success), "builds " & Path & " " & Result'Image);
      Pdflib.Text.Extract (List, Extracted, Messages, Result);
      return Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Pdflib.Text.Text (Extracted));
   end Text_Of;
begin
   Ada.Directories.Create_Directory (Folder);
   Write (Source, Letters);
   Inputs.Append (Source);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 6,
           "a copy for fast web view saved" & Stage'Image & Index'Image);
   declare
      Copy : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Target));
      Lin : constant Natural := Ada.Strings.Fixed.Index (Copy, "<</Linearized 1/L ");
   begin
      Assert (Lin in 1 .. 1_024, "the linearization dictionary starts the copy");
      Assert (Ada.Strings.Fixed.Index (Copy, "/N 2/T ", Lin) > 0, "it gives the two pages");
      Assert (Text_Of (Target, 1) = "AAAABBBB" and then Text_Of (Target, 2) = "CCCC",
              "the copy's pages " & Text_Of (Target, 1) & " " & Text_Of (Target, 2));
   end;
   Assert (Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Source)) = [for B of Letters => Character'Val (B)],
           "the source is unchanged");
   --  A protected document, which opens without a password and changes only with its owner's (pdflib D75): the
   --  copy is linearized and protected as it was.
   declare
      Doc : Pdflib.Documents.Document;
      Lock : aliased Pdflib.Security.Protection;
      Result : Pdflib.Status;
      Bytes : Ada.Strings.Unbounded.Unbounded_String;
      procedure Collect (Data : Pdflib.Byte_Array) is
      begin
         Ada.Strings.Unbounded.Append (Bytes, String'[for B of Data => Character'Val (B)]);
      end Collect;
   begin
      Pdflib.Documents.Open_Memory (Doc, Letters, Pdflib.Limits.Default_Profile, Result, Repair => False);
      Pdflib.Security.Protect (Lock, "", "keeper", (Modify => False, others => True));
      Pdflib.Page_Copies.Write (Doc, [(Page => 1, others => <>), (Page => 2, others => <>)], Collect'Access, Result,
                                Protect => Lock'Access);
      Assert (Pdflib."=" (Result, Pdflib.Success), "the protected document " & Result'Image);
      Write (Locked_Source, [for C of Ada.Strings.Unbounded.To_String (Bytes) => Pdflib.Byte (Character'Pos (C))]);
   end;
   Second := True;
   Index := 0;
   Stage := 0;
   Inputs.Clear;
   Inputs.Append (Locked_Source);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 6,
           "a copy of a protected document for fast web view saved" & Stage'Image & Index'Image);
   declare
      Copy : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Target));
      Lin : constant Natural := Ada.Strings.Fixed.Index (Copy, "<</Linearized 1/L ");
   begin
      Assert (Lin in 1 .. 1_024, "the protected copy is linearized");
      Assert (Ada.Strings.Fixed.Index (Copy, "/Encrypt ") > 0 and then Ada.Strings.Fixed.Index (Copy, "/V 5/R 6") > 0
              and then Ada.Strings.Fixed.Index (Copy, "(AAAABBBB)") = 0, "and protected, its content encrypted");
      Assert (Text_Of (Target, 1) = "AAAABBBB" and then Text_Of (Target, 2) = "CCCC",
              "the protected copy's pages " & Text_Of (Target, 1) & " " & Text_Of (Target, 2));
   end;
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Linearize_Check;
