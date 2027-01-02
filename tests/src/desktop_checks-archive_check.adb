with Pdflib.Accessibility;
with Ada.Strings.Fixed;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Pdflib.Archival_Copies;
with Pdflib.Diagnostics;
with Pdflib.Display_Lists;
with Pdflib.Documents;
with Pdflib.Limits;
with Pdflib.Text;
with Viewer_Archival;

separate (Desktop_Checks)
procedure Archive_Check is
   use type Guikit.Draw.Accessibility_Role;
   use type Pdflib.Archival_Copies.Level;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/archive-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/letters.pdf";
   Target : constant String := Folder & "/letters-a.pdf";
   Inked : constant String := Folder & "/inked.pdf";
   Inked_Target : constant String := Folder & "/inked-a.pdf";
   First_Target : constant String := Folder & "/letters-a1.pdf";
   Unicode_Target : constant String := Folder & "/letters-a2u.pdf";
   Tagged_Path : constant String := Folder & "/tagged.pdf";
   Bare_Path : constant String := Folder & "/bare.pdf";
   Described_Target : constant String := Folder & "/described.pdf";
   --  1: the check of a document a copy can fix, then its copy; 2: the check of that copy; 3: a copy refused;
   --  4: with PDF/A-1b chosen, the check and the copy of the first document.
   --  5: with PDF/A-2u chosen, the copy of the first document. 6: the accessibility check of the first document, and
   --  7: of a tagged one that meets its rules. 8: with PDF/A-2a chosen, the check of the first document.
   --  9: an accessible copy of a tagged document without a language, a title or alternative text.
   type Phase_Kind is
     (Fixing, Rechecking, Refusing, First_Part, Unicode_Part, Accessible, Accessible_Clean, Structured, Described);
   Phase : Phase_Kind := Fixing;
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage, Typed_Count : Natural := 0;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   function Shows (Value : String) return Boolean is
     (for some N of Tree => Ada.Strings.Unbounded.Index (N.Name, Value) > 0);
   --  Whether one node names every part.
   function Shows_All (First, Second, Third : String) return Boolean is
     (for some N of Tree => Ada.Strings.Unbounded.Index (N.Name, First) > 0
                            and then Ada.Strings.Unbounded.Index (N.Name, Second) > 0
                            and then Ada.Strings.Unbounded.Index (N.Name, Third) > 0);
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
   --  Asks for a copy at Path, and goes to stage Next.
   procedure Save_To (Path : String; Send : in out Viewer_Desktop.Input; First, Next : Natural) is
   begin
      if Stage = First then
         Run ("save_archival", Send, First + 1);
      elsif Stage = First + 1 then
         if Shows (Text ("archival_hint")) then
            Stage := First + 2;
         end if;
      elsif Stage = First + 2 then
         Type_In (Path, Send, First + 3);
      else
         Send.Key := K.Enter;
         Stage := Next;
      end if;
   end Save_To;
   procedure Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Phase is
         when Fixing =>
            case Stage is
               when 1 => Run ("check_archival", Send, 2);
               when 2 =>
                  --  The problems with their pages, and that a copy can fix them.
                  if Shows_All (Text ("archival_problems"), Text ("archival_font_not_embedded") & " ("
                                & Text ("archival_page") & " 1)", Text ("archival_fixable"))
                  then
                     Stage := 3;
                  end if;
               when 3 .. 6 => Save_To (Target, Send, 3, 7);
               when 7 =>
                  if Shows (Text ("archival_saved")) and then Ada.Directories.Exists (Target) then
                     Send.Stop := True;
                     Stage := 20;
                  end if;
               when others => null;
            end case;
         when Rechecking =>
            case Stage is
               when 1 => Run ("check_archival", Send, 2);
               when 2 =>
                  if Shows (Text ("archival_conforms")) then
                     Send.Stop := True;
                     Stage := 20;
                  end if;
               when others => null;
            end case;
         when Refusing =>
            case Stage is
               when 1 .. 4 => Save_To (Inked_Target, Send, 1, 5);
               when 5 =>
                  if Shows_All (Text ("archival_refused"), Text ("archival_colour_conflict"), Text ("archival_page"))
                  then
                     Send.Stop := True;
                     Stage := 20;
                  end if;
               when others => null;
            end case;
         when First_Part =>
            case Stage is
               when 1 => Run ("check_archival", Send, 2);
               when 2 =>
                  --  The level first, and PDF 1.7 now a problem too.
                  if Shows_All ("PDF/A-1b: " & Text ("archival_problems"), Text ("archival_version"),
                                Text ("archival_fixable"))
                  then
                     Stage := 3;
                  end if;
               when 3 .. 6 => Save_To (First_Target, Send, 3, 7);
               when 7 =>
                  if Shows ("PDF/A-1b: " & Text ("archival_saved")) and then Ada.Directories.Exists (First_Target)
                  then
                     Send.Stop := True;
                     Stage := 20;
                  end if;
               when others => null;
            end case;
         when Unicode_Part =>
            case Stage is
               when 1 .. 4 => Save_To (Unicode_Target, Send, 1, 5);
               when 5 =>
                  if Shows ("PDF/A-2u: " & Text ("archival_saved")) and then Ada.Directories.Exists (Unicode_Target)
                  then
                     Send.Stop := True;
                     Stage := 20;
                  end if;
               when others => null;
            end case;
         when Accessible =>
            case Stage is
               when 1 => Run ("check_accessibility", Send, 2);
               when 2 =>
                  --  Each problem with its first page when it has one.
                  if Shows_All ("PDF/UA-1: " & Text ("accessibility_problems"), Text ("accessibility_not_tagged"),
                                Text ("accessibility_font_not_embedded") & " (" & Text ("archival_page") & " 1)")
                  then
                     Send.Stop := True;
                     Stage := 20;
                  end if;
               when others => null;
            end case;
         when Accessible_Clean =>
            case Stage is
               when 1 => Run ("check_accessibility", Send, 2);
               when 2 =>
                  if Shows ("PDF/UA-1: " & Text ("accessibility_conforms")) then
                     Send.Stop := True;
                     Stage := 20;
                  end if;
               when others => null;
            end case;
         when Structured =>
            case Stage is
               when 1 => Run ("check_archival", Send, 2);
               when 2 =>
                  if Shows_All ("PDF/A-2a: " & Text ("archival_problems"), Text ("archival_not_tagged"),
                                Text ("archival_unfixable"))
                  then
                     Send.Stop := True;
                     Stage := 20;
                  end if;
               when others => null;
            end case;
         when Described =>
            --  The language proposed is kept, the title typed, the picture described with its page named, then the
            --  new file.
            case Stage is
               when 1 => Run ("save_accessible", Send, 2);
               when 2 =>
                  if Shows (Text ("accessible_language_hint")) then
                     Stage := 3;
                  end if;
               when 3 =>
                  Send.Key := K.Enter;
                  Stage := 4;
               when 4 =>
                  if Shows (Text ("accessible_title_hint")) then
                     Stage := 5;
                  end if;
               when 5 => Type_In ("Square", Send, 6);
               when 6 =>
                  Send.Key := K.Enter;
                  Stage := 7;
               when 7 =>
                  if Shows_All (Text ("accessible_picture_hint"), "(1 / 1", Text ("page") & " 1)") then
                     Stage := 8;
                  end if;
               when 8 => Type_In ("A grey square", Send, 9);
               when 9 =>
                  Send.Key := K.Enter;
                  Stage := 10;
               when 10 =>
                  if Shows (Text ("accessible_target_hint")) then
                     Stage := 11;
                  end if;
               when 11 => Type_In (Described_Target, Send, 12);
               when 12 =>
                  Send.Key := K.Enter;
                  Stage := 13;
               when 13 =>
                  if Shows (Text ("accessible_saved")) and then Ada.Directories.Exists (Described_Target) then
                     Send.Stop := True;
                     Stage := 20;
                  end if;
               when others => null;
            end case;
      end case;
   end Steps;
   procedure Inspect
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded PDF/A check " & Phase'Image & Stage'Image);
      if Stage = 0 then
         if Index > 30 and then Shows (Text ("page") & " 1 / ") then
            Stage := 1;
         end if;
      else
         Steps (Send);
      end if;
   end Inspect;
   --  Two pages of 200 by 200 sharing a Helvetica font that is not embedded, in device RGB: AAAABBBB on the first,
   --  CCCC on the second. With Ink, the first page is in device CMYK, which a copy cannot fix.
   function Letters (Ink : Boolean := False) return Pdflib.Byte_Array is
      W : Pdflib.Testing.Writer.Writer;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R 6 0 R] /Count 2 /MediaBox [0 0 200 200] >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>");
      W.Stream (4, "", (if Ink then "0 0 0 1 k" else "1 0 0 rg") & " BT /F1 20 Tf 45 100 Td (AAAABBBB) Tj ET");
      W.Object (5, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>");
      W.Object (6, "<< /Type /Page /Parent 2 0 R /Contents 7 0 R /Resources << /Font << /F1 5 0 R >> >> >>");
      W.Stream (7, "", "BT /F1 20 Tf 45 100 Td (CCCC) Tj ET");
      W.Classic_Xref ("<< /Size 8 /Root 1 0 R >>");
      return W.Bytes;
   end Letters;
   --  A tagged page meeting the rules of PDF/UA-1 pdflib checks: a grey square marked as a figure with alternative
   --  text and a frame marked as an artifact, no text, the language, the title shown, and XMP naming PDF/UA-1 and a
   --  title. Bare leaves out the language, the title and the alternative text, which an accessible copy adds.
   function Tagged_Page (Bare : Boolean := False) return Pdflib.Byte_Array is
      W : Pdflib.Testing.Writer.Writer;
      XMP : constant String :=
        "<x:xmpmeta xmlns:x=""adobe:ns:meta/""><rdf:RDF xmlns:rdf=""http://www.w3.org/1999/02/22-rdf-syntax-ns#"">"
        & "<rdf:Description rdf:about="""" xmlns:pdfuaid=""http://www.aiim.org/pdfua/ns/id/"""
        & " xmlns:dc=""http://purl.org/dc/elements/1.1/""><pdfuaid:part>1</pdfuaid:part><dc:title><rdf:Alt>"
        & (if Bare then "" else "<rdf:li xml:lang=""x-default"">A square</rdf:li>") & "</rdf:Alt></dc:title>"
        & "</rdf:Description></rdf:RDF>"
        & "</x:xmpmeta>";
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R " & (if Bare then "" else "/Lang (en) ")
                & "/MarkInfo << /Marked true >>"
                & (if Bare then "" else " /ViewerPreferences << /DisplayDocTitle true >>")
                & " /StructTreeRoot 5 0 R /Metadata 8 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Contents 4 0 R /StructParents 0 >>");
      W.Stream (4, "", "/Artifact BMC 0 0 200 5 re f EMC /Figure <</MCID 0>> BDC 0.5 g 50 50 100 100 re f EMC");
      W.Object (5, "<< /Type /StructTreeRoot /K 6 0 R /ParentTree 7 0 R >>");
      W.Object (6, "<< /Type /StructElem /S /Figure /P 5 0 R /Pg 3 0 R "
                & (if Bare then "" else "/Alt (A grey square) ")
                & "/K 0 >>");
      W.Object (7, "<< /Nums [0 [6 0 R]] >>");
      W.Stream (8, "/Type /Metadata /Subtype /XML", XMP);
      W.Classic_Xref ("<< /Size 9 /Root 1 0 R >>");
      return W.Bytes;
   end Tagged_Page;
   procedure Write (Path : String; Data : Pdflib.Byte_Array) is
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Path);
      Pdflib.Byte_Array'Write (Stream (Output), Data);
      Close (Output);
   end Write;
   --  The PDF at Path, opened with the standard fonts.
   procedure Open (Path : String; Doc : in out Pdflib.Documents.Document) is
      Result : Pdflib.Status;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Path));
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "opens " & Path & " " & Result'Image);
      Pdflib.Documents.Set_Standard_Font_Directory (Doc, Root & "share/fonts/urw-base35", Result);
   end Open;
   function Text_Of (Path : String; Page : Positive) return String is
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Display_Lists.Display_List;
      Extracted : Pdflib.Text.Extracted_Text;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
   begin
      Open (Path, Doc);
      Pdflib.Display_Lists.Build (List, Doc, Page, Messages, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success), "builds " & Path & " " & Result'Image);
      Pdflib.Text.Extract (List, Extracted, Messages, Result);
      return Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Pdflib.Text.Text (Extracted));
   end Text_Of;
   procedure Show_One (Path : String; Next : Phase_Kind; What : String) is
   begin
      Phase := Next;
      Index := 0;
      Stage := 0;
      Inputs.Clear;
      Inputs.Append (Path);
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                   Observe_Tree => Capture'Access) and then Stage = 20,
              What & Stage'Image & Index'Image);
   end Show_One;
begin
   Ada.Directories.Create_Directory (Folder);
   Write (Source, Letters);
   Write (Inked, Letters (Ink => True));
   Show_One (Source, Fixing, "the problems named and a PDF/A copy saved");
   declare
      Copy : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Target));
      Doc : Pdflib.Documents.Document;
      Found : Pdflib.Archival_Copies.Report;
      Result : Pdflib.Status;
   begin
      Assert (Ada.Strings.Fixed.Index (Copy, "<pdfaid:part>2</pdfaid:part>") > 0
              and then Ada.Strings.Fixed.Index (Copy, "/FontFile3 ") > 0
              and then Ada.Strings.Fixed.Index (Copy, "/S/GTS_PDFA1") > 0,
              "the copy names PDF/A-2b, embeds Helvetica and has an output intent");
      Open (Target, Doc);
      Pdflib.Archival_Copies.Check (Doc, Found, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success) and then Pdflib.Archival_Copies.Conforms (Found),
              "pdflib finds nothing in the copy");
      Assert (Text_Of (Target, 1) = "AAAABBBB" and then Text_Of (Target, 2) = "CCCC",
              "the copy's pages " & Text_Of (Target, 1) & " " & Text_Of (Target, 2));
   end;
   Assert (Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Source)) = [for B of Letters => Character'Val (B)],
           "the source is unchanged");
   Show_One (Target, Rechecking, "the copy checked as PDF/A-2b");
   Show_One (Inked, Refusing, "a copy of device CMYK refused");
   Assert (not Ada.Directories.Exists (Inked_Target), "and nothing written");
   declare
      Store : Viewer_Files.Owner;
      Chosen : Viewer_Settings.Config;
   begin
      Assert (Viewer_Files.Acquire (Store, Folder & "/state") and then Viewer_Settings.Load (Store, Chosen),
              "settings load");
      Assert (Chosen.Archival_Level = 4, "PDF/A-2b unless chosen");
      Chosen.Archival_Level := 2;
      Assert (Viewer_Settings.Save (Store, Chosen), "PDF/A-1b chosen");
   end;
   Show_One (Source, First_Part, "a PDF/A-1b check and copy");
   declare
      Copy : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (First_Target));
      Doc : Pdflib.Documents.Document;
      Found : Pdflib.Archival_Copies.Report;
      Result : Pdflib.Status;
   begin
      Assert (Copy (Copy'First .. Copy'First + 7) = "%PDF-1.4"
              and then Ada.Strings.Fixed.Index (Copy, "<pdfaid:part>1</pdfaid:part>") > 0
              and then Ada.Strings.Fixed.Index (Copy, "/Subtype/Type1C") > 0,
              "the copy is PDF 1.4, names PDF/A-1b and embeds Helvetica as a CFF program");
      Open (First_Target, Doc);
      Pdflib.Archival_Copies.Check (Doc, Found, Result, Part => Pdflib.Archival_Copies.A_1B);
      Assert (Pdflib."=" (Result, Pdflib.Success) and then Pdflib.Archival_Copies.Conforms (Found),
              "pdflib finds nothing in the copy at PDF/A-1b");
      Assert (Text_Of (First_Target, 1) = "AAAABBBB", "the copy's first page " & Text_Of (First_Target, 1));
   end;
   declare
      Store : Viewer_Files.Owner;
      Chosen : Viewer_Settings.Config;
   begin
      Assert (Viewer_Files.Acquire (Store, Folder & "/state") and then Viewer_Settings.Load (Store, Chosen),
              "settings load again");
      Chosen.Archival_Level := 5;
      Assert (Viewer_Settings.Save (Store, Chosen), "PDF/A-2u chosen");
   end;
   Show_One (Source, Unicode_Part, "a PDF/A-2u copy");
   declare
      Copy : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Unicode_Target));
      Doc : Pdflib.Documents.Document;
      Found : Pdflib.Archival_Copies.Report;
      Result : Pdflib.Status;
   begin
      Assert (Ada.Strings.Fixed.Index (Copy, "<pdfaid:part>2</pdfaid:part>") > 0
              and then Ada.Strings.Fixed.Index (Copy, "<pdfaid:conformance>U<") > 0, "the copy names PDF/A-2u");
      Open (Unicode_Target, Doc);
      Pdflib.Archival_Copies.Check (Doc, Found, Result, Part => Pdflib.Archival_Copies.A_2U);
      Assert (Pdflib."=" (Result, Pdflib.Success) and then Pdflib.Archival_Copies.Conforms (Found),
              "pdflib finds nothing in the copy at PDF/A-2u");
   end;
   Show_One (Source, Accessible, "the accessibility check naming each problem");
   Write (Tagged_Path, Tagged_Page);
   Show_One (Tagged_Path, Accessible_Clean, "a tagged document meeting the accessibility rules checked");
   declare
      Store : Viewer_Files.Owner;
      Chosen : Viewer_Settings.Config;
   begin
      Assert (Viewer_Files.Acquire (Store, Folder & "/state") and then Viewer_Settings.Load (Store, Chosen),
              "settings load a third time");
      Chosen.Archival_Level := 3;
      Assert (Viewer_Archival.Level_Of (Chosen.Archival_Level) = Pdflib.Archival_Copies.A_2A
              and then Viewer_Settings.Save (Store, Chosen), "PDF/A-2a chosen");
   end;
   Show_One (Source, Structured, "a PDF/A-2a check of an untagged document");
   Write (Bare_Path, Tagged_Page (Bare => True));
   Show_One (Bare_Path, Described, "an accessible copy with a language, a title and alternative text");
   declare
      Doc : Pdflib.Documents.Document;
      Found : Pdflib.Accessibility.Report;
      Result : Pdflib.Status;
      Copy : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Described_Target));
      Source_Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Bare_Path));
      Copied : Pdflib.Documents.Document;
   begin
      Assert (Copy'Length > Source_Data'Length
              and then Copy (Copy'First .. Copy'First + Source_Data'Length - 1) = Source_Data,
              "the copy keeps the document's bytes and adds an update");
      Open (Bare_Path, Doc);
      Pdflib.Accessibility.Check (Doc, Found, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success) and then not Pdflib.Accessibility.Conforms (Found),
              "the document itself lacks them");
      Open (Described_Target, Copied);
      Pdflib.Accessibility.Check (Copied, Found, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success) and then Pdflib.Accessibility.Conforms (Found),
              "pdflib finds nothing in the accessible copy");
      Assert (Ada.Strings.Fixed.Index (Copy, "<rdf:li xml:lang=""x-default"">Square</rdf:li>") > 0,
              "the copy's metadata has the title");
   end;
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Archive_Check;
