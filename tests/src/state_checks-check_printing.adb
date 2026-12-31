with Ada.Environment_Variables;
with Ada.Text_IO;
with Hostkit;
with Hostkit.Host;
with Fixture_PDFs;
with Pdflib.Layers;
with Pdflib.Optional_Content;
with Pdflib.Testing.Encryptor;
with Pdflib.Testing.Writer;
with Viewer_Printing;
separate (State_Checks)
--  Printing through a fake lp and lpstat (tests/bin/fake_spooler), so nothing reaches a printer:
--  the lpstat output read, lp's arguments, the PDF or the page pictures handed over, a password
--  asked for, and the temporary files gone afterwards.
procedure Check_Printing is
   package P renames Viewer_Printing;
   package Env renames Ada.Environment_Variables;
   use type Hostkit.String_Vectors.Vector;
   use type D.File_Size;
   Spooler : constant String := D.Full_Name (Root & "tests/bin/fake_spooler");
   Spool : constant String := Temp & "/spool";
   Log : constant String := Spool & "/log.txt";
   Two_Pages : constant String := Temp & "/print-two.pdf";
   Locked : constant String := Temp & "/print-locked.pdf";

   --  The lines lp was given, LC_ALL first.
   function Logged return Hostkit.String_Vectors.Vector is
      File : Ada.Text_IO.File_Type;
      Result : Hostkit.String_Vectors.Vector;
   begin
      Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Log);
      while not Ada.Text_IO.End_Of_File (File) loop
         Result.Append (To_Unbounded_String (Ada.Text_IO.Get_Line (File)));
      end loop;
      Ada.Text_IO.Close (File);
      return Result;
   end Logged;

   function Has (Lines : Hostkit.String_Vectors.Vector; Text : String) return Boolean is
     (Lines.Contains (To_Unbounded_String (Text)));

   --  Two pages, or one encrypted with the user password "u".
   function Document (User : String; Encrypt : Boolean) return String is
      package Enc renames Pdflib.Testing.Encryptor;
      ID : constant String := "0123456789abcdef";
      E : constant Enc.Encryption := Enc.Make ((others => <>), User, "owner", ID);
      W : Pdflib.Testing.Writer.Writer;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 100] >>");
      W.Object (4, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 100] >>");
      if Encrypt then
         W.Object (5, Enc.Dictionary (E));
         W.Classic_Xref ("<< /Size 6 /Root 1 0 R /Encrypt 5 0 R /ID [" & Enc.Hex (ID) & " " & Enc.Hex (ID) & "] >>");
      else
         W.Classic_Xref ("<< /Size 5 /Root 1 0 R >>");
      end if;
      return [for B of W.Bytes => Character'Val (B)];
   end Document;

   --  The notes on page 1 of a spooled PDF.
   function Spooled_Notes (Path : String) return Natural is
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Annotations.Annotation_List;
      Log_List : Pdflib.Diagnostics.Diagnostic_List;
   begin
      Pdflib.Documents.Open_File (Doc, Path, Pdflib.Limits.Default_Profile, Code, Repair => False);
      Assert (Code = Pdflib.Success, "spooled PDF opens " & Code'Image);
      Pdflib.Annotations.Get_Annotations (Doc, 1, List, Log_List, Code);
      return List.Length;
   end Spooled_Notes;

   --  The layers of a spooled PDF as "name:on" or "name:off", in order.
   function Spooled_Layers (Path : String) return String is
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Layers.Layer_List;
      Log_List : Pdflib.Diagnostics.Diagnostic_List;
      Text : Unbounded_String;
   begin
      Pdflib.Documents.Open_File (Doc, Path, Pdflib.Limits.Default_Profile, Code, Repair => False);
      Assert (Code = Pdflib.Success, "spooled PDF opens " & Code'Image);
      Pdflib.Layers.Get_Layers (Doc, List, Log_List, Code);
      for I in 1 .. List.Length loop
         Append (Text, Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode
                   (Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (List.Element (I).Name))
                 & (if List.Element (I).Initially_On then ":on " else ":off "));
      end loop;
      return To_String (Text);
   end Spooled_Layers;

   procedure Reset_Spool is
   begin
      if D.Exists (Spool) then
         D.Delete_Tree (Spool);
      end if;
      D.Create_Directory (Spool);
   end Reset_Spool;

   Note : constant Mark := (Kind => Viewer_State.Note, Page => 1, Anchor => (20.0, 30.0),
                            Body_Text => To_Unbounded_String ("printed note"), others => <>);
   Names : Hostkit.String_Vectors.Vector;
   Default : Unbounded_String;
   Pages : Pdflib.Page_Copies.Choice_Vectors.Vector;
   Marked : Snapshot;
   Job : P.Options;
   Lines : Hostkit.String_Vectors.Vector;
   Empty : constant Copies.Fill_Vectors.Vector := Copies.Fill_Vectors.Empty_Vector;
   --  What lpstat says, page lists and lp's arguments.
   procedure Check_Lists is
   begin
      --  What lpstat says.
      Assert (P.Destinations ("office" & ASCII.LF & ASCII.LF & "  home " & ASCII.LF & "office")
              = Hostkit.String_Vectors."&" (To_Unbounded_String ("office"), To_Unbounded_String ("home")),
              "destinations read");
      Assert (P.Default_Of ("system default destination: home" & ASCII.LF) = "home"
              and then P.Default_Of ("no system default destination" & ASCII.LF) = "", "default read");
      --  Windows lists its printers through GDI, which no fake stands in for.
      if Hostkit.Host."/=" (Hostkit.Host.Current, Hostkit.Host.Windows) then
         P.Find_Printers (Names, Default);
         Assert (Natural (Names.Length) = 2 and then To_String (Default) = "home", "printers found through lpstat");
      end if;
      --  Page lists.
      Job.Pages := To_Unbounded_String ("1-3,7,8,5");
      Assert (P.Chosen (Job, 9, Pages) and then P.Page_Ranges (Pages) = "1-3,7-8,5", "page ranges");
      Job.Pages := To_Unbounded_String ("3-1x");
      Assert (not P.Chosen (Job, 9, Pages), "a page list that does not read");
      --  lp's arguments.
      Job := (Printer => To_Unbounded_String ("office"), Copies => 2, Two_Sided => True, others => <>);
      Lines := P.Arguments (Job, "Report", "2", Hostkit.String_Vectors."&" (Hostkit.String_Vectors.Empty_Vector,
                                                                            To_Unbounded_String ("-x.pdf")));
      Assert (Has (Lines, "-d") and then Has (Lines, "office") and then Has (Lines, "2")
              and then Has (Lines, "sides=two-sided-long-edge") and then Has (Lines, "Report")
              and then Has (Lines, "page-ranges=2") and then Has (Lines, "./-x.pdf"), "lp arguments");
   end Check_Lists;
begin
   P.Spooler := To_Unbounded_String (Spooler);
   P.Lister := To_Unbounded_String (Spooler);
   Env.Set ("FAKE_SPOOLER_LOG", Log);
   Env.Set ("FAKE_SPOOLER_EXIT", "0");
   Assert (F.Write (Two_Pages, Document ("", False)) and then F.Write (Locked, Document ("u", True)), "print fixtures");
   Check_Lists;
   --  The PDF itself, page 2 only, in the C locale.
   Reset_Spool;
   Marked := Inspect (Two_Pages);
   Job := (Pages => To_Unbounded_String ("2"), others => <>);
   Assert (P.Print (Marked, Two_Pages, Job, Empty, "Two", Hostkit.Host.Linux) = Ready, "printed as it is");
   Lines := Logged;
   Assert (Has (Lines, "LC_ALL=C") and then Has (Lines, "page-ranges=2") and then Has (Lines, Two_Pages)
           and then Has (Lines, "fit-to-page"), "the document itself to lp");
   --  With a note: a copy holding it, gone once lp has it.
   Reset_Spool;
   Assert (Put (Marked, Note), "a note to print");
   Job := (others => <>);
   Assert (P.Print (Marked, Two_Pages, Job, Empty, "Two", Hostkit.Host.Linux) = Ready, "printed with marks");
   Lines := Logged;
   Assert (Spooled_Notes (Spool & "/spooled-1.pdf") = 1, "the note in the PDF lp was given");
   Assert (not D.Exists (To_String (Lines.Last_Element)), "the copy with marks deleted afterwards");
   Job.Marks := False;
   Reset_Spool;
   Assert (P.Print (Marked, Two_Pages, Job, Empty, "Two", Hostkit.Host.Linux) = Ready
           and then Has (Logged, Two_Pages), "marks left out on request");
   --  Layers switched in the tab: printed from a copy that starts with them, without marks when asked.
   declare
      Layered : constant String := Temp & "/print-layers.pdf";
      Choices : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices;
   begin
      Assert (F.Write (Layered, [for B of Fixture_PDFs.Layered => Character'Val (B)]), "layered fixture");
      Choices (1) := (6, True);
      Choices (2) := (5, False);
      Reset_Spool;
      Assert (P.Print (Inspect (Layered), Layered, Job, Empty, "Layers", Hostkit.Host.Linux, Choices) = Ready,
              "printed with the layers switched");
      Assert (Spooled_Layers (Spool & "/spooled-1.pdf") = "Alpha:off Beta:on Gamma:on Delta:off ",
              "the PDF lp was given starts with the tab's layers: " & Spooled_Layers (Spool & "/spooled-1.pdf"));
      Assert (Spooled_Notes (Spool & "/spooled-1.pdf") = 0, "and without marks");
      Reset_Spool;
      Assert (P.Print (Inspect (Layered), Layered, Job, Empty, "Layers", Hostkit.Host.Linux) = Ready
              and then Has (Logged, Layered), "without switched layers the document itself");
      D.Delete_File (Layered);
   end;
   --  A queue that refuses.
   Env.Set ("FAKE_SPOOLER_EXIT", "1");
   Assert (P.Print (Marked, Two_Pages, Job, Empty, "Two", Hostkit.Host.Linux) = Failed, "a refusing queue");
   Env.Set ("FAKE_SPOOLER_EXIT", "0");
   --  Encrypted with a password: the pages as pictures, after the password.
   Reset_Spool;
   Marked := Inspect_Locked (Locked, "u");
   Assert (P.As_Pictures (Marked, Hostkit.Host.Linux) and then P.As_Pictures (Inspect (Two_Pages), Hostkit.Host.Windows)
           and then not P.As_Pictures (Inspect (Two_Pages), Hostkit.Host.Linux), "which jobs go as pictures");
   Assert (P.Print (Marked, Locked, Job, Empty, "Locked", Hostkit.Host.Linux) = Needs_Password, "asks");
   Hold_Key ("u");
   Assert (P.Print (Marked, Locked, Job, Empty, "Locked", Hostkit.Host.Linux) = Ready, "pictures with the password");
   Assert (D.Exists (Spool & "/spooled-1.png") and then D.Exists (Spool & "/spooled-2.png")
           and then not D.Exists (Spool & "/spooled-3.png"), "one picture a page");
   Assert (D.Size (Spool & "/spooled-1.png") > 0, "a picture with content");
   --  The Windows path on a host without GDI printing refuses without writing anything. On Windows it would print.
   if Hostkit.Host."/=" (Hostkit.Host.Current, Hostkit.Host.Windows) then
      Reset_Spool;
      Assert (P.Print (Inspect (Two_Pages), Two_Pages, Job, Empty, "Two", Hostkit.Host.Windows) = Failed
              and then not D.Exists (Log), "no Windows spooler here");
   end if;
   D.Delete_Tree (Spool);
end Check_Printing;
