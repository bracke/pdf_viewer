with Fixture_PDFs;
separate (Desktop_Checks)
procedure Reflow_Check is
   use Ada.Strings.Unbounded;
   package F renames Viewer_Files;
   Path : constant String := Ada.Directories.Full_Name (".") & "/reflow-" & F.Random_ID & ".pdf";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage : Natural := 0;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   --  A node named exactly Value: a row of the reflowed text, not the page it came from.
   function Shows (Value : String) return Boolean is (for some N of Tree => To_String (N.Name) = Value);
   function Mentions (Value : String) return Boolean is
     (for some N of Tree => Ada.Strings.Unbounded.Index (N.Name, Value) > 0);
   function Names return String is
      Result : Unbounded_String;
   begin
      for N of Tree loop
         Append (Result, " [" & To_String (N.Name) & "]");
      end loop;
      return To_String (Result);
   end Names;
   --  The first node whose name has Value, in the tree's order, which is the order drawn.
   function First_Of (Value : String) return Natural is
   begin
      for I in 1 .. Tree.Last_Index loop
         if Ada.Strings.Unbounded.Index (Tree (I).Name, Value) > 0 then
            return I;
         end if;
      end loop;
      return Natural'Last;
   end First_Of;
   procedure Inspect (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input) is
      pragma Unreferenced (Active, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 2_000, "bounded reflow" & Stage'Image & ":" & Names);
      if Stage = 0 then
         Assert (not Shows ("Name   |   Age"), "the page, not its text, before Ctrl+Alt+R");
         Stage := 1;
         Send.Key := K.R;
         Send.Primary := True;
         Send.Alt := True;
      elsif Stage = 1 and then Shows ("Report") and then Shows ("In brief") and then Shows ("Name   |   Age")
        and then Shows ("Bob   |   45") and then Shows ("After the picture")
      then
         Assert (Mentions (Text ("reflow_on")), "the reflow message");
         Stage := 2;
         Send.Key := K.Page_Down;
      elsif Stage = 2 and then Page = 2 and then Mentions ("Left column line 1 text")
        and then Mentions ("Right column line 4 text")
      then
         Assert (not Shows ("Report"), "the first page's text gone with it");
         Assert (First_Of ("Left column line 1") < First_Of ("Right column line 1"), "the left column first");
         Assert (not Shows ("Left column line 1 text Left column line 2 text Left column line 3 text Left column "
                            & "line 4 text"), "a paragraph wider than the window wrapped: " & Names);
         Stage := 3;
         Send.Key := K.Down;
      elsif Stage = 3 then
         --  Two paragraphs, both shown: scrolling further keeps them in view.
         Assert (Mentions ("Right column line 1 text"), "the last rows stay in view");
         Stage := 4;
         Send.Key := K.Escape;
      elsif Stage = 4 and then Mentions (Text ("reflow_off")) then
         Assert (not Mentions ("Left column line 1 text"), "the page shown again");
         Stage := 5;
         Send.Stop := True;
      end if;
   end Inspect;
begin
   declare
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Path);
      Pdflib.Byte_Array'Write (Stream (Output), Fixture_PDFs.Rich_Layout);
      Close (Output);
   end;
   Inputs.Append (Path);
   begin
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Observe_Tree => Capture'Access)
              and then Stage = 5, "reflow" & Stage'Image);
   exception
      when others =>  --  AQ: audited exception boundary. Remove the generated document and propagate.
         Ada.Directories.Delete_File (Path);
         raise;
   end;
   Ada.Directories.Delete_File (Path);
end Reflow_Check;
