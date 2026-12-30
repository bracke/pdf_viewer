with Pdflib.Testing.Writer;

separate (Desktop_Checks)
--  Compare with another version from the command menu: the path typed, the comparison run on the writer
--  task, and the Changes section of the sidebar listing what differs.
procedure Compare_Check is
   Folder : constant String := Ada.Directories.Full_Name (".") & "/compare-" & Viewer_Files.Random_ID;
   Older : constant String := Folder & "/older.pdf";
   Newer : constant String := Folder & "/newer.pdf";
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
         if Guikit.Draw."=" (Tree (I).Role, Guikit.Draw.Role_Menu_Item)
           and then Ada.Strings.Unbounded.To_String (Tree (I).Name) = Name and then Tree (I).Enabled
         then
            return I;
         end if;
      end loop;
      return 0;
   end Find;
   --  Opens the command menu and runs "Compare with another version".
   procedure Run (Send : in out Viewer_Desktop.Input) is
   begin
      if not (for some N of Tree => Guikit.Draw."=" (N.Role, Guikit.Draw.Role_Menu_Item)) then
         Send.Key := K.F1;
      elsif Find (Text ("compare_documents")) = 0 then
         Seek (Tree, Text ("compare_documents"), Send);
      else
         Send.Activate := Find (Text ("compare_documents"));
         Stage := 2;
      end if;
   end Run;
   --  Types the other version's path, sends it, and waits for the changes in the sidebar.
   procedure Enter_Path (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 3 =>
            Send.Character_Input := Wide_Wide_Character'Val (Character'Pos (Older (Older'First + Typed_Count)));
            Typed_Count := Typed_Count + 1;
            if Typed_Count = Older'Length then
               Stage := 4;
            end if;
         when 4 =>
            Send.Key := K.Enter;
            Stage := 5;
         when others =>
            if Shows (Text ("compare_done") & " 2") and then Shows (Text ("compare_changes"))
              and then Shows ("dog  ->  cat") and then Shows (Text ("change_added"))
            then
               Send.Stop := True;
               Stage := 6;
            end if;
      end case;
   end Enter_Path;
   procedure Inspect
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded compare check" & Stage'Image);
      case Stage is
         when 0 =>
            if Index > 30 and then Shows (Text ("page") & " 1 / 2") then
               Stage := 1;
            end if;
         when 1 => Run (Send);
         when 2 =>
            if Shows (Text ("compare_hint")) then
               Stage := 3;
            end if;
         when 3 .. 5 => Enter_Path (Send);
         when others => null;
      end case;
   end Inspect;
   procedure Write_PDF (Path, First, Second : String) is
      use Ada.Streams.Stream_IO;
      W : Pdflib.Testing.Writer.Writer;
      Page : constant String := "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 100] "
        & "/Resources << /Font << /F 7 0 R >> >> /Contents ";
      Output : File_Type;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>");
      W.Object (3, Page & "5 0 R >>");
      W.Object (4, Page & "6 0 R >>");
      W.Stream (5, "", "BT /F 12 Tf 12 60 Td (" & First & ") Tj ET");
      W.Stream (6, "", "BT /F 12 Tf 12 60 Td (" & Second & ") Tj ET");
      W.Object (7, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>");
      W.Classic_Xref ("<< /Size 8 /Root 1 0 R >>");
      Create (Output, Out_File, Path);
      Pdflib.Byte_Array'Write (Stream (Output), Pdflib.Testing.Writer.Bytes (W));
      Close (Output);
   end Write_PDF;
begin
   Ada.Directories.Create_Directory (Folder);
   Write_PDF (Older, "The quick brown fox jumps over the lazy dog", "Second page words");
   Write_PDF (Newer, "The quick brown fox jumps over the lazy cat", "Second page with new words");
   Inputs.Append (Newer);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 6,
           "versions compared" & Stage'Image);
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Compare_Check;
