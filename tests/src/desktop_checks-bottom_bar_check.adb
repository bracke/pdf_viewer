separate (Desktop_Checks)
procedure Bottom_Bar_Check is
   use type Guikit.Draw.Accessibility_Role;
   use Ada.Strings.Unbounded;
   Path : constant String := Root & "tests/fixtures/basic.pdf";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage : Natural := 0;
   Slider : Guikit.Draw.Accessibility_Node;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   --  The last node whose name starts with Prefix, and ends with Suffix when one is given: the bottom bar's are
   --  published after the toolbar's.
   function Named (Prefix : String; Suffix : String := "") return Guikit.Draw.Accessibility_Node is
   begin
      for N of reverse Tree loop
         if Length (N.Name) >= Prefix'Length and then Slice (N.Name, 1, Prefix'Length) = Prefix
           and then (Suffix = "" or else Tail (N.Name, Suffix'Length) = Suffix)
         then
            return N;
         end if;
      end loop;
      raise Program_Error with "no node " & Prefix & Stage'Image;
   end Named;
   function Shows (Name : String) return Boolean is (for some N of Tree => To_String (N.Name) = Name);
   function Kilobytes return String is
      Image : constant String := Long_Long_Integer'Image
        ((Long_Long_Integer (Ada.Directories.Size (Path)) + 1023) / 1024);
   begin
      return Image (Image'First + 1 .. Image'Last);
   end Kilobytes;
   function Press (Pointer : Viewer_Desktop.Pointer_Action; X : Integer) return Viewer_Desktop.Input is
     (Pointer => Pointer, X => X, Y => Slider.Y + Slider.Height / 2, others => <>);
   --  The bar shows the page, the size in kilobytes and pages and the zoom; a press at the slider's left end
   --  sets the least zoom, a drag to its right end the most.
   procedure Inspect (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input) is
      pragma Unreferenced (Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 2_000, "bounded bottom bar" & Stage'Image);
      case Stage is
         when 0 =>
            if Active.Pages > 0 and then Shows (Kilobytes & " kB  " & Character'Val (16#C2#) & Character'Val (16#B7#)
                                                 & Active.Pages'Image & " "
                                                 & Text (if Active.Pages = 1 then "page_unit" else "pages_unit"))
            then
               Assert (Named (Text ("go_to")).Role = Guikit.Draw.Role_Button, "page field");
               Assert (Shows (Text ("page") & " 1 /" & Active.Pages'Image), "page shown");
               Slider := Named (Text ("zoom_percent") & " ", "%");
               Assert (Slider.Y > 300, "zoom slider in the bottom bar" & Slider.Y'Image);
               Stage := 1;
               Send := Press (Viewer_Desktop.Down, Slider.X + 12);
            end if;
         when 1 =>
            Assert (Named (Text ("zoom_percent") & " ", "%").Name = Text ("zoom_percent") & " 10%",
                    "least zoom: " & To_String (Named (Text ("zoom_percent") & " ", "%").Name));
            Stage := 2;
            Send := Press (Viewer_Desktop.Move, Slider.X + Slider.Width - 12);
         when 2 =>
            Stage := 3;
            Send := Press (Viewer_Desktop.Up, Slider.X + Slider.Width - 12);
         when 3 =>
            Assert (Named (Text ("zoom_percent") & " ", "%").Name = Text ("zoom_percent") & " 800%",
                    "most zoom: " & To_String (Named (Text ("zoom_percent") & " ", "%").Name));
            Stage := 4;
            Send.Stop := True;
         when others =>
            null;
      end case;
   end Inspect;
begin
   Inputs.Append (Path);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Observe_Tree => Capture'Access)
           and then Stage = 4, "bottom bar" & Stage'Image);
end Bottom_Bar_Check;
