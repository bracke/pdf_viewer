with Fixture_PDFs;
separate (Desktop_Checks)
--  The tab bar as Files draws it: two documents' tabs along the window's top, the shown one with a close
--  button and the New Tab button after them; a press on the close button closes that tab and leaves the other.
procedure Tab_Bar_Check is
   use type Guikit.Draw.Accessibility_Role;
   use Ada.Strings.Unbounded;
   package F renames Viewer_Files;
   Base : constant String := Ada.Directories.Full_Name (".") & "/tab-bar-" & F.Random_ID;
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage : Natural := 0;
   Target : Guikit.Draw.Accessibility_Node;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   function Count (Role : Guikit.Draw.Accessibility_Role) return Natural is
   begin
      return Result : Natural := 0 do
         for N of Tree loop
            Result := Result + (if N.Role = Role then 1 else 0);
         end loop;
      end return;
   end Count;
   function Button (Name : String) return Guikit.Draw.Accessibility_Node is
   begin
      for N of Tree loop
         if N.Role = Guikit.Draw.Role_Button and then To_String (N.Name) = Name and then N.Y < 32 then
            return N;
         end if;
      end loop;
      raise Program_Error with "no tab bar button " & Name & Stage'Image;
   end Button;
   function At_Target (Pointer : Viewer_Desktop.Pointer_Action) return Viewer_Desktop.Input is
     (Pointer => Pointer, X => Target.X + Target.Width / 2, Y => Target.Y + Target.Height / 2, others => <>);
   procedure Inspect (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input) is
      pragma Unreferenced (Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded tab bar" & Stage'Image);
      case Stage is
         when 0 =>
            if Active.Pages > 0 and then Count (Guikit.Draw.Role_Tab) = 2 then
               Assert ((for all N of Tree => N.Role /= Guikit.Draw.Role_Tab or else (N.Y = 0 and then N.Height = 32)),
                       "the tabs along the window's top");
               Assert (Button (Text ("choose")).X = 2 * 154, "the New Tab button after the two tabs");
               Target := Button (Text ("close_tab"));
               Stage := 1;
               Send := At_Target (Viewer_Desktop.Down);
            end if;
         when 1 =>
            Stage := 2;
            Send := At_Target (Viewer_Desktop.Up);
         when 2 =>
            if Count (Guikit.Draw.Role_Tab) = 1 and then Active.Pages > 0 then
               Stage := 3;
               Send.Stop := True;
            end if;
         when others => null;
      end case;
   end Inspect;
begin
   for I in 1 .. 2 loop
      declare
         use Ada.Streams.Stream_IO;
         Output : File_Type;
         Path : constant String := Base & I'Image (2 .. 2) & ".pdf";
      begin
         Create (Output, Out_File, Path);
         Pdflib.Byte_Array'Write (Stream (Output), Fixture_PDFs.Blank_Pages (I + 1));
         Close (Output);
         Inputs.Append (Path);
      end;
   end loop;
   begin
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Observe_Tree => Capture'Access)
              and then Stage = 3, "tab bar" & Stage'Image);
   exception
      when others =>  --  AQ: audited exception boundary. Remove the generated documents and propagate.
         for P of Inputs loop
            Ada.Directories.Delete_File (P);
         end loop;
         raise;
   end;
   for P of Inputs loop
      Ada.Directories.Delete_File (P);
   end loop;
end Tab_Bar_Check;
