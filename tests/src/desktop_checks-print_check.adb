with Ada.Environment_Variables;
with Ada.Text_IO;
with Hostkit.Host;
with Hostkit.Printing;
with Viewer_Printing;

separate (Desktop_Checks)
--  Ctrl+P finds the printers through a fake lpstat and opens the print dialog on the default one;
--  page 2, two copies, both sides, A4 and portrait chosen with the keys reach a fake lp, so nothing
--  is printed; the preview shows the one sheet side, and Page Down stays on it. Windows prints through
--  the system, which no fake stands in for: there the dialog opens on the system's default printer
--  and nothing is sent.
procedure Print_Check is
   On_Windows : constant Boolean := Hostkit.Host."=" (Hostkit.Host.Current, Hostkit.Host.Windows);
   Folder : constant String := Ada.Directories.Full_Name (".") & "/print-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/two.pdf";
   Log : constant String := Folder & "/log.txt";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage : Natural := 0;
   W : Pdflib.Testing.Writer.Writer;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   function Shows (Value : String) return Boolean is
     (for some N of Tree => Ada.Strings.Unbounded.Index (N.Name, Value) > 0);
   --  A row's label as the dialog shows it, as Files': without the colon some languages end it with.
   function Bare (Label : String) return String is
     (if Label'Length > 0 and then Label (Label'Last) in ':' | ' ' then Bare (Label (Label'First .. Label'Last - 1))
      else Label);
   --  The node named Name of Role, the last one when there are several.
   function Find (Role : Guikit.Draw.Accessibility_Role; Name : String) return Guikit.Draw.Accessibility_Node is
      use type Guikit.Draw.Accessibility_Role;
   begin
      for N of reverse Tree loop
         if N.Role = Role and then Ada.Strings.Unbounded.To_String (N.Name) = Name then
            return N;
         end if;
      end loop;
      raise Program_Error with "no node " & Name & Stage'Image;
   end Find;
   function Has_Row (Key : String) return Boolean is
     (for some N of Tree => Ada.Strings.Unbounded.To_String (N.Name) = Bare (Text (Key)));
   --  What a setting's row shows: the label names its value, which it describes.
   function Value (Key : String) return String is
     (Ada.Strings.Unbounded.To_String (Find (Guikit.Draw.Role_Static_Text, Bare (Text (Key))).Description));
   --  A press at the middle of the dialog's button named Name.
   function Press (Name : String) return Viewer_Desktop.Input is
      B : constant Guikit.Draw.Accessibility_Node := Find (Guikit.Draw.Role_Button, Name);
   begin
      return (Pointer => Viewer_Desktop.Down, X => B.X + B.Width / 2, Y => B.Y + B.Height / 2, others => <>);
   end Press;
   --  The choices made, then the paper and orientation rows, the preview and Page Down.
   procedure Layout_Stage (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 7 =>
            Assert (Value ("print_copies") = "2" and then Value ("print_two_sided") = Text ("on_state"),
                    "choices shown");
            Send.Key := K.Down;
            Stage := 8;
         when 8 | 10 =>
            Send.Key := K.Down;
            Stage := Stage + 1;
         when 9 | 11 =>
            Send.Key := K.Right;
            Stage := Stage + 1;
         when 12 =>
            Assert (Value ("print_paper") = Text ("paper_a4")
                    and then Value ("print_orientation") = Text ("orientation_portrait"),
                    "paper and orientation shown");
            Assert (Shows (Text ("print_sheet") & " 1 / 1"), "the preview of the one sheet side");
            Send.Key := K.Page_Down;
            Stage := 13;
         when 13 =>
            Assert (Shows (Text ("print_sheet") & " 1 / 1"), "Page Down stays on the last side");
            --  The copies' step buttons, then the Print button, as Files' dialog is used with the pointer.
            Send := Press (Bare (Text ("print_copies")) & " +");
            Stage := 16;
         when others => null;
      end case;
   end Layout_Stage;
   --  The copies' step buttons, then the Print button.
   procedure Click_Stage (Send : in out Viewer_Desktop.Input) is
   begin
      if Stage = 16 then
         Assert (Value ("print_copies") = "3", "the + button adds a copy");
         Send := Press (Bare (Text ("print_copies")) & " -");
         Stage := 17;
      else
         Assert (Value ("print_copies") = "2", "the - button takes one away");
         Send := Press (Text ("print_document"));
         Stage := 14;
      end if;
   end Click_Stage;
   procedure Inspect
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded print check" & Stage'Image);
      case Stage is
         when 0 =>
            if Index > 30 and then Shows (Text ("page") & " 1 / 2") then
               Send.Key := K.P;
               Send.Primary := True;
               Stage := 1;
            end if;
         when 1 =>
            if Has_Row ("print_printer") and then On_Windows then
               Assert (Value ("print_printer") = Hostkit.Printing.Default_Printer
                       or else Hostkit.Printing.Default_Printer = "",
                       "the system's default printer chosen: " & Value ("print_printer"));
               Send.Stop := True;
               Stage := 15;
            elsif Has_Row ("print_printer") then
               Assert (Value ("print_printer") = "home", "the default printer chosen");
               Assert (Find (Guikit.Draw.Role_Static_Text, Bare (Text ("print_printer"))).Focused,
                       "the printer row ringed");
               Send.Key := K.Down;
               Stage := 2;
            end if;
         when 2 =>
            Send.Character_Input := '2';
            Stage := 3;
         when 3 | 5 =>
            Send.Key := K.Down;
            Stage := Stage + 1;
         when 4 | 6 =>
            Send.Key := K.Right;
            Stage := Stage + 1;
         when 7 .. 13 =>
            Layout_Stage (Send);
         when 16 | 17 =>
            Click_Stage (Send);
         when 14 =>
            if Shows (Text ("print_sent")) then
               Send.Stop := True;
               Stage := 15;
            end if;
            Assert (not Shows (Text ("print_failed")), "the job failed");
         when others => null;
      end case;
   end Inspect;
   function Logged (Line : String) return Boolean is
      File : Ada.Text_IO.File_Type;
      Found : Boolean := False;
   begin
      Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Log);
      while not Ada.Text_IO.End_Of_File (File) loop
         --  Every line read, so the end of the file is reached.
         if Ada.Text_IO.Get_Line (File) = Line then
            Found := True;
         end if;
      end loop;
      Ada.Text_IO.Close (File);
      return Found;
   end Logged;
begin
   Ada.Directories.Create_Directory (Folder);
   Viewer_Printing.Spooler := Ada.Strings.Unbounded.To_Unbounded_String
     (Ada.Directories.Full_Name (Root & "tests/bin/fake_spooler"));
   Viewer_Printing.Lister := Viewer_Printing.Spooler;
   Ada.Environment_Variables.Set ("FAKE_SPOOLER_LOG", Log);
   Ada.Environment_Variables.Set ("FAKE_SPOOLER_EXIT", "0");
   W.Header;
   W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
   W.Object (2, "<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>");
   W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 300] /Resources << >> >>");
   W.Object (4, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 300] /Resources << >> >>");
   W.Classic_Xref ("<< /Size 5 /Root 1 0 R >>");
   declare
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Source);
      Pdflib.Byte_Array'Write (Stream (Output), Pdflib.Testing.Writer.Bytes (W));
      Close (Output);
   end;
   Inputs.Append (Source);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 15,
           "printed from the dialog" & Stage'Image);
   Assert (On_Windows
           or else (Logged ("-d") and then Logged ("home") and then Logged ("-n") and then Logged ("2")
                    and then Logged ("sides=two-sided-long-edge") and then Logged ("page-ranges=2")
                    and then Logged (Source) and then Logged ("media=A4") and then Logged ("orientation-requested=3")),
           "lp was given the choices");
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Print_Check;
