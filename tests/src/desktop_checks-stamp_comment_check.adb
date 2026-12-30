with Ada.Strings.Fixed;

separate (Desktop_Checks)
--  The footer, comment import and comment export commands through their dialogs: the footer's text is offered
--  ready to use and the copy is written after its path; an XFDF file's note becomes a mark and its caret is
--  left out, and the marks, the note among them, are written to an FDF file.
procedure Stamp_Comment_Check is
   use type Guikit.Draw.Accessibility_Role;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/stamps-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/plain.pdf";
   Footed : constant String := Folder & "/footed.pdf";
   Comments : constant String := Folder & "/in.xfdf";
   Exported : constant String := Folder & "/out.fdf";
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
   procedure Wait_For (Key : String; Next : Natural) is
   begin
      if Shows (Text (Key)) then
         Stage := Next;
      end if;
   end Wait_For;
   procedure Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 1 => Run ("stamp_footer", Send, 2);
         when 2 => Wait_For ("stamp_footer_hint", 3);
         when 3 =>
            --  The footer's text as offered.
            if (for some N of Tree => Ada.Strings.Unbounded.To_String (N.Description) = "Page {page} of {pages}") then
               Send.Key := K.Enter;
               Stage := 4;
            end if;
         when 4 => Wait_For ("stamp_target_hint", 5);
         when 5 => Type_In (Footed, Send, 6);
         when 6 =>
            Send.Key := K.Enter;
            Stage := 7;
         when 7 =>
            if Shows (Text ("stamped_saved")) and then Ada.Directories.Exists (Footed) then
               Stage := 8;
            end if;
         when 8 => Run ("import_comments", Send, 9);
         when 9 => Wait_For ("import_comments_hint", 10);
         when 10 => Type_In (Comments, Send, 11);
         when 11 =>
            Send.Key := K.Enter;
            Stage := 12;
         when 12 =>
            --  One note taken, the caret left out.
            if Shows (Text ("comments_imported") & " 1  " & Text ("comments_skipped") & " 1") then
               Stage := 13;
            end if;
         when 13 => Run ("export_comments", Send, 14);
         when 14 => Wait_For ("export_comments_hint", 15);
         when 15 => Type_In (Exported, Send, 16);
         when 16 =>
            Send.Key := K.Enter;
            Stage := 17;
         when 17 =>
            if Shows (Text ("comments_exported")) and then Ada.Directories.Exists (Exported) then
               Send.Stop := True;
               Stage := 18;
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
      Assert (Index < 6_000, "bounded stamp and comment check" & Stage'Image);
      if Stage = 0 then
         if Index > 30 and then Shows (Text ("page") & " 1 / 1") then
            Stage := 1;
         end if;
      else
         Steps (Send);
      end if;
   end Inspect;
   function Plain return Pdflib.Byte_Array is
      W : Pdflib.Testing.Writer.Writer;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Contents 4 0 R >>");
      W.Stream (4, "", "0 0 1 rg 20 20 50 50 re f");
      W.Classic_Xref ("<< /Size 5 /Root 1 0 R >>");
      return W.Bytes;
   end Plain;
   procedure Write (Path, Data : String) is
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Path);
      String'Write (Stream (Output), Data);
      Close (Output);
   end Write;
   function Has (Path, Part : String) return Boolean is
     (Ada.Strings.Fixed.Index (Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Path)), Part) > 0);
begin
   Ada.Directories.Create_Directory (Folder);
   Write (Source, [for B of Plain => Character'Val (B)]);
   Write (Comments, "<?xml version=""1.0"" encoding=""UTF-8""?><xfdf xmlns=""http://ns.adobe.com/xfdf/""><annots>"
          & "<text page=""0"" rect=""40,40,60,60"" color=""#4B87FF""><contents>imported</contents></text>"
          & "<caret page=""0"" rect=""1,1,5,5""/></annots></xfdf>");
   Inputs.Append (Source);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 18,
           "footer, import and export" & Stage'Image & Index'Image);
   Assert (Has (Footed, "(Page 1 of 1)"), "the copy's footer");
   Assert (Has (Exported, "%FDF-1.2") and then Has (Exported, "(imported)"), "the note exported as FDF");
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Stamp_Comment_Check;
