with Fixture_PDFs;
separate (Desktop_Checks)
procedure Layers_Check is
   use Ada.Strings.Unbounded;
   Path : constant String := Ada.Directories.Full_Name (".") & "/layers-" & Viewer_Files.Random_ID & ".pdf";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage : Natural := 0;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   --  A node named exactly Value: a row of the reflowed text.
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
   --  The sidebar row of the layer Name in state State ("on_state" or "off_state").
   function Row_Text (Name, State : String) return String is (Text ("layer") & "  " & Name & "  " & Text (State));
   --  The node whose name begins with Value, else 0.
   function Node (Value : String) return Natural is
   begin
      for I in 1 .. Tree.Last_Index loop
         if Ada.Strings.Unbounded.Index (Tree (I).Name, Value) = 1 then
            return I;
         end if;
      end loop;
      return 0;
   end Node;
   procedure Inspect (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input) is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded layers check" & Stage'Image & ":" & Names);
      case Stage is
         when 0 =>
            if Mentions (Text ("layers_found")) and then Index > 30 then
               Send.Key := K.F4;
               Stage := 1;
            end if;
         when 1 =>
            if Node (Row_Text ("Alpha", "on_state")) > 0 and then Node (Row_Text ("Beta", "off_state")) > 0
              and then Node (Row_Text ("Delta", "off_state")) > 0
            then
               Assert (Mentions (Row_Text ("Gamma", "on_state") & "  " & Text ("layer_locked")), "a locked layer");
               Send.Key := K.R;
               Send.Primary := True;
               Send.Alt := True;
               Stage := 2;
            end if;
         when 2 =>
            if Shows ("Alpha words") and then Shows ("Gamma words") then
               Assert (not Shows ("Beta words") and then not Shows ("Delta words"), "layers off at first are hidden");
               Send.Activate := Node (Row_Text ("Beta", "off_state"));
               Stage := 3;
            end if;
         when 3 =>
            if Node (Row_Text ("Beta", "on_state")) > 0 and then Shows ("Beta words") then
               Send.Activate := Node (Row_Text ("Delta", "off_state"));
               Stage := 4;
            end if;
         when 4 =>
            if Node (Row_Text ("Delta", "on_state")) > 0 and then Shows ("Delta words") then
               Assert (Node (Row_Text ("Beta", "off_state")) > 0, "one layer of a radio group on");
               if not Shows ("Beta words") then
                  Send.Activate := Node (Row_Text ("Gamma", "on_state"));
                  Stage := 5;
               end if;
            end if;
         when 5 =>
            if Mentions (Text ("layer_locked_message")) then
               Assert (Node (Row_Text ("Gamma", "on_state")) > 0 and then Shows ("Gamma words"), "a locked layer kept");
               Send.Stop := True;
               Stage := 6;
            end if;
         when others => null;
      end case;
   end Inspect;
begin
   declare
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Path);
      Pdflib.Byte_Array'Write (Stream (Output), Fixture_PDFs.Layered);
      Close (Output);
   end;
   Inputs.Append (Path);
   begin
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Observe_Tree => Capture'Access)
              and then Stage = 6, "layers" & Stage'Image);
   exception
      when others =>  --  AQ: audited exception boundary. Remove the generated document and propagate.
         Ada.Directories.Delete_File (Path);
         raise;
   end;
   Ada.Directories.Delete_File (Path);
end Layers_Check;
