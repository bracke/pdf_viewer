with Pdflib.Diagnostics;
with Pdflib.Documents;
with Pdflib.Forms;
with Pdflib.Limits;
with Pdflib.Navigation;

separate (Desktop_Checks)
procedure Link_Edit_Check is
   use type Guikit.Draw.Accessibility_Role;
   use type Pdflib.Navigation.Target_Kind;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/links-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/linked.pdf";
   Target : constant String := Folder & "/copy.pdf";
   First : constant String := "https://example.org/first";
   Second : constant String := "https://example.org/second";
   Old : constant String := "oldvalue";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage, Typed_Count : Natural := 0;
   W : Pdflib.Testing.Writer.Writer;
   Shown : Boolean;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   function Shows (Value : String) return Boolean is
     (for some N of Tree => Ada.Strings.Unbounded.Index (N.Name, Value) > 0);
   --  The node whose name ends with Value, or 0.
   function Node (Value : String) return Natural is
   begin
      for I in 1 .. Tree.Last_Index loop
         declare
            Name : constant String := Ada.Strings.Unbounded.To_String (Tree (I).Name);
         begin
            if Name'Length >= Value'Length and then Name (Name'Last - Value'Length + 1 .. Name'Last) = Value then
               return I;
            end if;
         end;
      end loop;
      return 0;
   end Node;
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
   --  Whether the text field shows Value.
   function Field_Holds (Value : String) return Boolean is
     (for some N of Tree => N.Role = Guikit.Draw.Role_Text_Input
                              and then Ada.Strings.Unbounded.To_String (N.Description) = Value);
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
      Assert (Index < 3_000, "bounded link check" & Stage'Image);
      case Stage is
         when 0 =>
            if Index > 30 and then Shows (Text ("page") & " 1 / 2") then
               Send.Key := K.F4;
               Stage := 1;
            end if;
         when 1 =>
            if Node (First) > 0 and then Node (Second) > 0 and then Node ("Old  " & Old) > 0 then
               Stage := 2;
            end if;
         --  The first link goes to page 2 instead.
         when 2 =>
            Send.Select_Node := Node (First);
            Stage := 3;
         when 3 => Run ("retarget_link", Send, 4);
         when 4 =>
            if Shows (Text ("link_hint")) then
               Assert (Field_Holds (First), "the dialog holds the link's target");
               Stage := 5;
            end if;
         when 5 =>
            Send.Key := K.Backspace;
            Typed_Count := Typed_Count + 1;
            if Typed_Count = First'Length then
               Typed_Count := 0;
               Stage := 6;
            end if;
         when 6 => Type_In ("2", Send, 7);
         when 7 =>
            Send.Key := K.Enter;
            Stage := 8;
         when 8 =>
            if Shows (Text ("link_retargeted"))
              and then Node (Text ("link_retargeted_row") & "  " & Text ("page") & " 2") > 0
            then
               Stage := 9;
            end if;
         --  The second is removed, then the copy saved.
         when 9 =>
            Send.Select_Node := Node (Second);
            Stage := 10;
         when 10 => Run ("remove_annotation", Send, 11);
         when 11 =>
            if Shows (Text ("annotation_removed")) and then Node (Text ("annotation_removed_row") & "  " & Second) > 0
            then
               Stage := 30;
            end if;
         --  The form field is removed as well.
         when 30 =>
            Send.Select_Node := Node ("Old  " & Old);
            Stage := 31;
         when 31 => Run ("remove_annotation", Send, 32);
         when 32 =>
            if Node (Text ("annotation_removed_row") & "  Old  " & Old) > 0 then
               Stage := 12;
            end if;
         when 12 => Run ("export_pdf", Send, 13);
         when 13 => Type_In (Target, Send, 14);
         when 14 =>
            Send.Key := K.Enter;
            Stage := 15;
         when 15 =>
            if Shows (Text ("exported")) then
               Send.Stop := True;
               Stage := 16;
            end if;
         when others => null;
      end case;
   end Inspect;
begin
   Ada.Directories.Create_Directory (Folder);
   W.Header;
   W.Object (1, "<< /Type /Catalog /Pages 2 0 R /AcroForm << /Fields [7 0 R] >> >>");
   W.Object (2, "<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>");
   W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 400] /Annots [5 0 R 6 0 R 7 0 R] >>");
   W.Object (4, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 400] >>");
   W.Object (5, "<< /Type /Annot /Subtype /Link /Rect [20 20 100 60] /A << /S /URI /URI (" & First & ") >> >>");
   W.Object (6, "<< /Type /Annot /Subtype /Link /Rect [20 200 100 240] /A << /S /URI /URI (" & Second & ") >> >>");
   W.Object (7, "<< /Type /Annot /Subtype /Widget /Rect [200 20 300 40] /FT /Tx /T (Old) /V (" & Old & ") /P 3 0 R >>");
   W.Classic_Xref ("<< /Size 8 /Root 1 0 R >>");
   declare
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Source);
      Pdflib.Byte_Array'Write (Stream (Output), Pdflib.Testing.Writer.Bytes (W));
      Close (Output);
   end;
   Inputs.Append (Source);
   Shown := Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                 Observe_Tree => Capture'Access);
   Assert (Shown and then Stage = 16,
           "a link given a new target, another and a form field removed, and saved" & Stage'Image);
   declare
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Navigation.Link_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Target));
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "copy opens " & Result'Image);
      Pdflib.Navigation.Get_Links (Doc, 1, List, Messages, Result);
      Assert (Pdflib.Navigation.Length (List) = 1
              and then Pdflib.Navigation.Element (List, 1).Target.Kind = Pdflib.Navigation.Internal_Destination
              and then Pdflib.Navigation.Element (List, 1).Target.Destination.Page = 2,
              "only the first link, going to page 2, in the copy" & Pdflib.Navigation.Length (List)'Image);
      declare
         Form : Pdflib.Forms.Form_Info;
         Fields : Pdflib.Forms.Field_List;
         Widgets : Pdflib.Forms.Widget_List;
      begin
         Pdflib.Forms.Get_Fields (Doc, Form, Fields, Messages, Result);
         Pdflib.Forms.Get_Widgets (Doc, 1, Widgets, Messages, Result);
         Assert (Fields.Length = 0 and then Widgets.Length = 0,
                 "the removed form field is in neither the form nor the page:" & Fields.Length'Image);
      end;
   end;
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Link_Edit_Check;
