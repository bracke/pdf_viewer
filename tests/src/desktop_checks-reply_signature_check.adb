with Ada.Strings.Fixed;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Pdflib.Display_Lists;
with Pdflib.Pages;
with Pdflib.Text;
with Pdflib.Annotations;
with Pdflib.Diagnostics;
with Pdflib.Documents;
with Pdflib.Limits;
with Viewer_Signature_Picture;

separate (Desktop_Checks)
procedure Reply_Signature_Check is
   use type Guikit.Draw.Accessibility_Role;
   use type Pdflib.Annotations.Annotation_Kind;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/reply-sign-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/letter.pdf";
   Target : constant String := Folder & "/answered.pdf";
   Summary : constant String := Folder & "/summary.pdf";
   Paged : constant String := Folder & "/paged.pdf";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage, Typed : Natural := 0;
   --  Whether the second window run, which sorts and filters the comments, is going: one run would pass the
   --  headless time limit.
   Second : Boolean := False;
   Shown : Boolean;
   W : Pdflib.Testing.Writer.Writer;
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
   --  The top of the first node whose name holds Value, or -1 when none does.
   function Top (Value : String) return Integer is
   begin
      for N of Tree loop
         if Ada.Strings.Unbounded.Index (N.Name, Value) > 0 then
            return N.Y;
         end if;
      end loop;
      return -1;
   end Top;
   --  Whether both comments are listed, the one holding First above the one holding Second.
   function Above (First, Second : String) return Boolean is
     (Top (First) >= 0 and then Top (Second) >= 0 and then Top (First) < Top (Second));
   --  The page's node, or 0 while it is not shown.
   function Canvas return Natural is
   begin
      for I in 1 .. Tree.Last_Index loop
         if Tree (I).Role = Guikit.Draw.Role_Document then
            return I;
         end if;
      end loop;
      return 0;
   end Canvas;
   --  A press, move or release at DX, DY from the page's middle, once the page is shown.
   procedure Point (Kind : Viewer_Desktop.Pointer_Action; DX, DY : Integer; Send : out Viewer_Desktop.Input) is
      C : constant Natural := Canvas;
   begin
      Send := (others => <>);
      if C > 0 then
         Send := (Pointer => Kind, X => Tree (C).X + Tree (C).Width / 2 + DX,
                  Y => Tree (C).Y + Tree (C).Height / 2 + DY, others => <>);
         Stage := Stage + 1;
      end if;
   end Point;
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
   --  Type Value one character a frame, then press Enter and go to Next.
   procedure Type_In (Value : String; Send : in out Viewer_Desktop.Input; Next : Natural) is
   begin
      if Typed < Value'Length then
         Typed := Typed + 1;
         Send.Character_Input := Wide_Wide_Character'Val (Character'Pos (Value (Value'First + Typed - 1)));
      else
         Send.Key := K.Enter;
         Typed := 0;
         Stage := Next;
      end if;
   end Type_In;
   --  Whether a dialog asks for text in a field named Text (Hint).
   function Asks (Hint : String) return Boolean is
     (for some N of Tree => N.Role = Guikit.Draw.Role_Text_Input
                            and then Ada.Strings.Unbounded.To_String (N.Name) = Text (Hint));
   --  The document at Path.
   procedure Open (Path : String; Doc : out Pdflib.Documents.Document) is
      Result : Pdflib.Status;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Path));
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "opens " & Path & " " & Result'Image);
   end Open;
   function Pages_Of (Path : String) return Natural is
      Doc : Pdflib.Documents.Document;
   begin
      Open (Path, Doc);
      return Pdflib.Pages.Count (Doc);
   end Pages_Of;
   --  The text of page Page of the document at Path.
   function Text_Of (Path : String; Page : Positive) return String is
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Display_Lists.Display_List;
      Extracted : Pdflib.Text.Extracted_Text;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
   begin
      Open (Path, Doc);
      Pdflib.Documents.Set_Standard_Font_Directory (Doc, Root & "share/fonts/urw-base35", Result);
      Pdflib.Display_Lists.Build (List, Doc, Page, Messages, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success), "builds " & Path & " " & Result'Image);
      Pdflib.Text.Extract (List, Extracted, Messages, Result);
      return Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Pdflib.Text.Text (Extracted));
   end Text_Of;
   function Decoded return Boolean is
     (Viewer_Signature_Picture."=" (Viewer_Signature_Picture.Poll, Viewer_Signature_Picture.Ready));
   --  A note, a reply to it from the marks list, a typed signature placed with a click, a drawn one kept with
   --  Enter, then the copy with marks.
   procedure Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 1 => Run ("add_note", Send, 2);
         when 2 =>
            if Asks ("note") then
               Type_In ("Question", Send, 3);
            end if;
         when 3 => Run ("show_local", Send, 4);
         when 4 =>
            if Shows ("Question") or else (for some N of Tree => N.Role = Guikit.Draw.Role_Menu_Item) then
               Run ("set_note_icon", Send, 32);
            end if;
         when 32 =>
            if Shows (Text ("note_icon") & " " & Text ("icon_key")) then
               Stage := 33;
            end if;
         when 33 => Run ("reply_comment", Send, 5);
         when 5 =>
            if Asks ("reply_text") then
               Type_In ("Answer", Send, 6);
            end if;
         when 6 =>
            if Shows (Text ("reply")) and then Shows ("Answer") then
               Stage := 30;
            end if;
         when 30 => Run ("set_review_status", Send, 31);
         when 31 =>
            if Shows (Text ("review_status") & " " & Text ("status_accepted")) then
               Stage := 7;
            end if;
         when 7 => Run ("type_signature", Send, 8);
         when 8 =>
            if Asks ("signature_name_hint") then
               Type_In ("Ada", Send, 9);
            end if;
         when 9 =>
            if Shows (Text ("signature_place_hint")) and then Canvas > 0 and then Decoded then
               Point (Viewer_Desktop.Down, 0, 0, Send);
            end if;
         when 10 => Point (Viewer_Desktop.Up, 0, 0, Send);
         when 11 =>
            if Shows (Text ("signature_placed")) then
               Send.Key := K.Escape;
               Stage := 12;
            end if;
         when 12 => Run ("draw_signature", Send, 13);
         when 13 =>
            if Shows (Text ("signature_draw_hint")) and then Canvas > 0 then
               Point (Viewer_Desktop.Down, -100, 80, Send);
            end if;
         when 14 => Point (Viewer_Desktop.Move, -70, 60, Send);
         when 15 => Point (Viewer_Desktop.Up, -40, 90, Send);
         when 16 =>
            if Shows (Text ("mark_added")) then
               Send.Key := K.Enter;
               Stage := 17;
            end if;
         when 17 =>
            if Shows (Text ("signature_drawn")) then
               Send.Key := K.Escape;
               Stage := 18;
            end if;
         when 18 => Run ("export_pdf", Send, 19);
         when 19 =>
            if Asks ("export_hint") then
               Type_In (Target, Send, 20);
            end if;
         when 20 =>
            Assert (not Shows (Text ("export_failed")) and then not Shows (Text ("limit")),
                    "the copy with marks written");
            if Shows (Text ("exported")) then
               Stage := 40;
            end if;
         when 40 => Run ("save_summary", Send, 41);
         when 41 =>
            if Asks ("summary_hint") then
               Type_In (Summary, Send, 42);
            end if;
         when 42 =>
            if Shows (Text ("summary_saved")) then
               Stage := 43;
            end if;
         when 43 => Run ("save_summary_pages", Send, 44);
         when 44 =>
            if Asks ("summary_hint") then
               Type_In (Paged, Send, 45);
            end if;
         when 45 =>
            if Shows (Text ("summary_saved")) then
               Send.Stop := True;
               Stage := 21;
            end if;
         --  Sorting: by author Ann's note goes above Bo's, by date the newer one; by kind both are notes, so
         --  they keep the page's order.
         when 52 => Run ("sort_comments", Send, 53);
         when 53 =>
            if Shows (Text ("comments_sorted") & " " & Text ("by_author")) and then Top ("Earlier") >= 0 then
               Assert (Above ("Theirs", "Earlier"), "by author, Ann's note first");
               Stage := 54;
            end if;
         when 54 => Run ("sort_comments", Send, 55);
         when 55 =>
            if Shows (Text ("comments_sorted") & " " & Text ("by_date")) and then Top ("Earlier") >= 0 then
               Assert (Above ("Theirs", "Earlier"), "by date, the newer note first");
               Stage := 56;
            end if;
         when 56 => Run ("sort_comments", Send, 57);
         when 57 =>
            if Shows (Text ("comments_sorted") & " " & Text ("by_kind")) and then Top ("Earlier") >= 0 then
               Assert (Above ("Earlier", "Theirs"), "by kind, the page's order kept");
               Stage := 46;
            end if;
         --  The comment filter: part of the document's own note lists it; letters typed over it, which the dialog
         --  shows chosen, list nothing.
         when 46 => Run ("filter_comments", Send, 47);
         when 47 =>
            if Asks ("filter_comments_hint") then
               Type_In ("heir", Send, 48);
            end if;
         when 48 =>
            if Shows (Text ("filter_set") & " heir") and then Shows ("Theirs") then
               Assert (not Shows ("Earlier"), "the filter lists only what holds it");
               Stage := 49;
            end if;
         when 49 => Run ("filter_comments", Send, 50);
         when 50 =>
            if Asks ("filter_comments_hint") then
               Type_In ("zz", Send, 51);
            end if;
         when 51 =>
            if Shows (Text ("filter_set") & " zz") then
               Assert (not Shows ("Theirs"), "the filter leaves out what does not hold it");
               Stage := 60;
            end if;
         --  The marks list: S moves its order on, from as kept to by page.
         when 60 => Run ("browse_marks", Send, 61);
         when 61 =>
            if Shows (Text ("edit_hint")) then
               Send.Key := K.S;
               Stage := 62;
            end if;
         when 62 =>
            if Shows (Text ("marks_sorted") & " " & Text ("by_page")) then
               Assert (Shows ("Question"), "the marks still listed");
               Send.Stop := True;
               Stage := 22;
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
      Assert (Index < 3_000, "bounded reply and signature check" & Stage'Image);
      if Stage = 0 then
         if Index > 30 and then Shows (Text ("page") & " 1 / 1") then
            Stage := (if Second then 52 else 1);
         end if;
      else
         Steps (Send);
      end if;
   end Inspect;
begin
   Ada.Directories.Create_Directory (Folder);
   W.Header;
   W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
   W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
   W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 400] /Annots [5 0 R 4 0 R] >>");
   W.Object (4, "<< /Type /Annot /Subtype /Text /Rect [20 360 40 380] /Contents (Theirs) /T (Ann)"
             & " /M (D:20260101000000Z) >>");
   W.Object (5, "<< /Type /Annot /Subtype /Text /Rect [60 360 80 380] /Contents (Earlier) /T (Bo)"
             & " /M (D:20240101000000Z) >>");
   W.Classic_Xref ("<< /Size 6 /Root 1 0 R >>");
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
   Assert (Shown and then Stage = 21, "a reply and two signatures made and saved" & Stage'Image);
   Second := True;
   Stage := 0;
   Index := 0;
   Shown := Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                 Observe_Tree => Capture'Access);
   Assert (Shown and then Stage = 22, "the comments sorted and filtered" & Stage'Image);
   declare
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Annotations.Annotation_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Target));
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "copy opens " & Result'Image);
      Pdflib.Annotations.Get_Annotations (Doc, 1, List, Messages, Result);
      Assert (List.Length = 7, "the document's two notes, the note, its reply, a status and two signatures:"
              & List.Length'Image);
      Assert (List.Element (3).Kind = Pdflib.Annotations.Text and then List.Element (3).Reply_To = 0
              and then List.Element (4).Kind = Pdflib.Annotations.Text and then List.Element (4).Reply_To = 3,
              "the reply answers the note" & List.Element (4).Reply_To'Image);
      Assert (Pdflib.Annotations."=" (List.Element (3).Icon, Pdflib.Annotations.Key)
              and then Pdflib.Annotations."=" (List.Element (4).Icon, Pdflib.Annotations.Comment),
              "the note keeps its key icon, the reply the comment icon");
      Assert (Pdflib.Annotations."=" (List.Element (5).State, Pdflib.Annotations.Accepted)
              and then List.Element (5).Reply_To in 3 .. 4, "the status accepts the note or its reply");
      Assert (List.Element (6).Kind = Pdflib.Annotations.Stamp
              and then List.Element (7).Kind = Pdflib.Annotations.Stamp,
              "the typed and the drawn signature as stamps");
   end;
   --  The summary lists every comment; with pages, the letter's page comes first and its comments after.
   declare
      Alone : constant String := Text_Of (Summary, 1);
      First : constant String := Text_Of (Paged, 1);
      After : constant String := Text_Of (Paged, 2);
      function Has (Within, Part : String) return Boolean is (Ada.Strings.Fixed.Index (Within, Part) > 0);
   begin
      Assert (Pages_Of (Summary) = 1 and then Has (Alone, "Theirs") and then Has (Alone, "Question")
              and then Has (Alone, "Answer") and then Has (Alone, Text ("status_accepted"))
              and then Has (Alone, Text ("page") & " 1"), "the summary lists the comments: " & Alone);
      Assert (Pages_Of (Paged) = 2 and then not Has (First, "Question") and then Has (After, "Question")
              and then Has (After, "Theirs"), "the page, then the summary of its comments: " & After);
   end;
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Reply_Signature_Check;
