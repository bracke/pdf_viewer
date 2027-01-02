separate (Desktop_Checks)
procedure Folder_Search_Check is
   use type Guikit.Draw.Accessibility_Role;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/folders-" & Viewer_Files.Random_ID;
   Shown : constant String := Folder & "/open.pdf";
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
   procedure Type_In (Value : String; Send : in out Viewer_Desktop.Input; Next : Natural) is
   begin
      Send.Character_Input := Wide_Wide_Character'Val (Character'Pos (Value (Value'First + Typed_Count)));
      Typed_Count := Typed_Count + 1;
      if Typed_Count = Value'Length then
         Typed_Count := 0;
         Stage := Next;
      end if;
   end Type_In;
   procedure Inspect
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded folder search" & Stage'Image);
      case Stage is
         when 0 =>
            if Index > 30 and then Shows (Text ("page") & " 1 / 1") then
               Stage := 1;
            end if;
         when 1 =>
            if not (for some N of Tree => N.Role = Guikit.Draw.Role_Menu_Item) then
               Send.Key := K.F1;
            elsif Find (Text ("search_folder")) = 0 then
               Seek (Tree, Text ("search_folder"), Send);
            else
               Send.Activate := Find (Text ("search_folder"));
               Stage := 2;
            end if;
         when 2 =>
            if Shows (Text ("folder_search_hint")) then
               Stage := 3;
            end if;
         when 3 => Type_In (Folder, Send, 4);
         when 4 =>
            Send.Key := K.Enter;
            Stage := 5;
         when 5 =>
            if Shows (Text ("folder_search_text_hint")) then
               Stage := 6;
            end if;
         when 6 => Type_In ("needle", Send, 7);
         when 7 =>
            Send.Key := K.Enter;
            Stage := 8;
         when 8 =>
            --  Both places listed, the folder's own file first, with their pages and the text as the page has it.
            if Shows (Text ("folder_search_results")) and then Shows ("later.pdf  " & Text ("page") & " 3: Needle")
              and then Shows ("open.pdf  " & Text ("page") & " 1: needle")
            then
               Send.Key := K.Down;
               Stage := 10;
            end if;
         when 10 =>
            Send.Key := K.Enter;
            Stage := 11;
         when 11 =>
            --  The second place, in a file not open yet: it opens at that page.
            if not Shows (Text ("folder_search_results")) and then Shows (Text ("page") & " 3 / 3") then
               Send.Stop := True;
               Stage := 20;
            end if;
         when others => null;
      end case;
   end Inspect;
   --  A PDF with one page for each text, in Helvetica.
   procedure Write (Path : String; First, Second, Third : String := "") is
      use Ada.Streams.Stream_IO;
      W : Pdflib.Testing.Writer.Writer;
      Output : File_Type;
      Count : constant Positive := (if Third /= "" then 3 elsif Second /= "" then 2 else 1);
      Texts : constant array (1 .. 3) of Ada.Strings.Unbounded.Unbounded_String :=
        [Ada.Strings.Unbounded.To_Unbounded_String (First), Ada.Strings.Unbounded.To_Unbounded_String (Second),
         Ada.Strings.Unbounded.To_Unbounded_String (Third)];
      Kids : constant String :=
        (case Count is when 1 => "10 0 R", when 2 => "10 0 R 12 0 R", when others => "10 0 R 12 0 R 14 0 R");
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [" & Kids & "] /Count" & Count'Image & " >>");
      W.Object (3, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>");
      for I in 1 .. Count loop
         W.Object (8 + 2 * I, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Resources << /Font << /F 3 0 R"
                   & " >> >> /Contents" & Natural'Image (9 + 2 * I) & " 0 R >>");
         W.Stream (9 + 2 * I, "", "BT /F 12 Tf 20 100 Td (" & Ada.Strings.Unbounded.To_String (Texts (I)) & ") Tj ET");
      end loop;
      W.Classic_Xref ("<< /Size" & Natural'Image (10 + 2 * Count) & " /Root 1 0 R >>");
      Create (Output, Out_File, Path);
      Pdflib.Byte_Array'Write (Stream (Output), W.Bytes);
      Close (Output);
   end Write;
begin
   Ada.Directories.Create_Directory (Folder);
   Ada.Directories.Create_Directory (Folder & "/older");
   Write (Shown, "a needle");
   Write (Folder & "/older/later.pdf", "hay", "more hay", "the Needle");
   Inputs.Append (Shown);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 20,
           "a folder searched, and the file of a place chosen opened at its page" & Stage'Image & Index'Image);
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Folder_Search_Check;
