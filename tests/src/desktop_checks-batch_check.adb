with Ada.Strings.Fixed;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Pdflib.Attachments;
with Pdflib.Diagnostics;
with Pdflib.Display_Lists;
with Pdflib.Documents;
with Pdflib.Forms;
with Pdflib.Geometry;
with Pdflib.Limits;
with Pdflib.Text;
with Pdflib.Metadata;
with Pdflib.Navigation;
with Pdflib.Pages;
with Ada.Strings.Wide_Wide_Unbounded;
with Imagelib;
with Imagelib.Encoding;
separate (Desktop_Checks)
procedure Batch_Check is
   use type Guikit.Draw.Accessibility_Role;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/batch-" & Viewer_Files.Random_ID;
   Target : constant String := Folder & "-copies";
   Shown : constant String := Folder & "/open.pdf";
   Marked : constant String := Folder & "-marked";
   Locked : constant String := Folder & "-locked";
   Pictures : constant String := Folder & "-pictures";
   Pictured : constant String := Folder & "/pictured.pdf";
   Described : constant String := Folder & "/described.pdf";
   Attached : constant String := Folder & "/attached.pdf";
   Labelled : constant String := Folder & "/labelled.pdf";
   Linked : constant String := Folder & "/linked.pdf";
   Drawn : constant String := Folder & "/drawn.pdf";
   Fielded : constant String := Folder & "/fielded.pdf";
   Boxed : constant String := Folder & "/boxed.pdf";
   Radioed : constant String := Folder & "/radioed.pdf";
   Listed : constant String := Folder & "/listed.pdf";
   Signable : constant String := Folder & "/signable.pdf";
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
   procedure Type_In (Value : String; Send : in out Viewer_Desktop.Input; Next : Natural) is
   begin
      Send.Character_Input := Wide_Wide_Character'Val (Character'Pos (Value (Value'First + Typed_Count)));
      Typed_Count := Typed_Count + 1;
      if Typed_Count = Value'Length then
         Typed_Count := 0;
         Stage := Next;
      end if;
   end Type_In;
   --  Stages First to First + 6: the batch command, the folder and the target Into; then stage Next.
   procedure Start_Batch (Into : String; First, Next : Natural; Send : in out Viewer_Desktop.Input) is
   begin
      if Stage = First then
         if not (for some N of Tree => N.Role = Guikit.Draw.Role_Menu_Item) then
            Send.Key := K.F1;
         elsif Find (Text ("batch_copies")) = 0 then
            Seek (Tree, Text ("batch_copies"), Send);
         else
            Send.Activate := Find (Text ("batch_copies"));
            Stage := First + 1;
         end if;
      elsif Stage = First + 1 then
         if Shows (Text ("batch_hint")) then
            Stage := First + 2;
         end if;
      elsif Stage = First + 2 then
         Type_In (Folder, Send, First + 3);
      elsif Stage = First + 3 then
         Send.Key := K.Enter;
         Stage := First + 4;
      elsif Stage = First + 4 then
         if Shows (Text ("batch_target_hint")) then
            Stage := First + 5;
         end if;
      elsif Stage = First + 5 then
         Type_In (Into, Send, First + 6);
      else
         Send.Key := K.Enter;
         Stage := Next;
      end if;
   end Start_Batch;
   --  From stage First: once the kinds are listed, Down Downs times and Enter; then stage Next.
   procedure Choose (Downs : Natural; First, Next : Natural; Send : in out Viewer_Desktop.Input) is
   begin
      if Stage = First then
         if Shows (Text ("batch_choose")) and then Shows (Text ("batch_watermarked"))
           and then Shows (Text ("batch_password_protected"))
         then
            Stage := First + 1;
         end if;
      elsif Stage <= First + Downs then
         Send.Key := K.Down;
         Stage := Stage + 1;
      else
         Send.Key := K.Enter;
         Stage := Next;
      end if;
   end Choose;
   --  Opens the command named Key from the command list once it is enabled; then stage Next.
   procedure Run (Key : String; Next : Natural; Send : in out Viewer_Desktop.Input) is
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
   --  Once Hint shows, types Value and Enter; stages First to First + 2, then stage Next.
   procedure Answer (Hint, Value : String; First, Next : Natural; Send : in out Viewer_Desktop.Input) is
   begin
      if Stage = First then
         if Shows (Text (Hint)) then
            Stage := First + 1;
         end if;
      elsif Stage = First + 1 then
         Type_In (Value, Send, First + 2);
      else
         Send.Key := K.Enter;
         Stage := Next;
      end if;
   end Answer;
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
   --  A press or release at DX, DY from the page's middle, once the page is shown; then the next stage.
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
   --  Once Hint shows, a box clicked at two corners, at X1, Y1 and X2, Y2 from the page's middle; then Next.
   procedure Box (Hint : String; X1, Y1, X2, Y2 : Integer; First, Next : Natural; Send : in out Viewer_Desktop.Input)
   is
   begin
      if Stage = First then
         if Shows (Text (Hint)) and then Canvas > 0 then
            Point (Viewer_Desktop.Down, X1, Y1, Send);
         end if;
      elsif Stage = First + 1 or else Stage = First + 3 then
         Send := (Pointer => Viewer_Desktop.Up, others => <>);
         Stage := (if Stage = First + 1 then First + 2 else Next);
      elsif Shows (Text ("crop_next")) then
         Point (Viewer_Desktop.Down, X2, Y2, Send);
      end if;
   end Box;
   procedure Inspect
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 6_000, "bounded batch" & Stage'Image);
      case Stage is
         when 0 =>
            if Index > 30 and then Shows (Text ("page") & " 1 / 1") then
               Stage := 1;
            end if;
         when 1 =>
            if not (for some N of Tree => N.Role = Guikit.Draw.Role_Menu_Item) then
               Send.Key := K.F1;
            elsif Find (Text ("batch_copies")) = 0 then
               Seek (Tree, Text ("batch_copies"), Send);
            else
               Send.Activate := Find (Text ("batch_copies"));
               Stage := 2;
            end if;
         when 2 =>
            if Shows (Text ("batch_hint")) then
               Stage := 3;
            end if;
         when 3 => Type_In (Folder, Send, 4);
         when 4 =>
            Send.Key := K.Enter;
            Stage := 5;
         when 5 =>
            if Shows (Text ("batch_target_hint")) then
               Stage := 6;
            end if;
         when 6 => Type_In (Target, Send, 7);
         when 7 =>
            Send.Key := K.Enter;
            Stage := 8;
         when 8 =>
            --  The kinds of copy, the PDF/A one with the level the settings choose.
            if Shows (Text ("batch_choose")) and then Shows (Text ("batch_pdf_a") & " (PDF/A-2b)")
              and then Shows (Text ("batch_fast_web_view"))
            then
               Send.Key := K.Down;
               Stage := 9;
            end if;
         when 9 =>
            Send.Key := K.Down;
            Stage := 10;
         when 10 =>
            Send.Key := K.Enter;
            Stage := 11;
         when 11 =>
            --  Both files copied, and the list closed.
            if not Shows (Text ("batch_choose")) and then Shows (Text ("batch_written") & " 2") then
               Stage := 12;
            end if;
         --  Watermarked copies, the sixth kind, with the text asked for.
         when 12 .. 18 => Start_Batch (Marked, 12, 19, Send);
         when 19 .. 25 => Choose (5, 19, 26, Send);
         when 26 =>
            if Shows (Text ("batch_watermark_hint")) then
               Stage := 27;
            end if;
         when 27 => Type_In ("DRAFT", Send, 28);
         when 28 =>
            Send.Key := K.Enter;
            Stage := 29;
         when 29 =>
            if not Shows (Text ("batch_watermark_hint")) and then Shows (Text ("batch_written") & " 2") then
               Stage := 30;
            end if;
         --  Copies with passwords, the fifth kind: the opening one, then the one for the permissions.
         when 30 .. 36 => Start_Batch (Locked, 30, 37, Send);
         when 37 .. 42 => Choose (4, 37, 43, Send);
         when 43 =>
            if Shows (Text ("new_password")) then
               Stage := 44;
            end if;
         when 44 => Type_In ("open", Send, 45);
         when 45 =>
            Send.Key := K.Enter;
            Stage := 46;
         when 46 =>
            if Shows (Text ("new_owner_password")) then
               Stage := 47;
            end if;
         when 47 => Type_In ("owner", Send, 48);
         when 48 =>
            Send.Key := K.Enter;
            Stage := 49;
         when 49 =>
            if not Shows (Text ("new_owner_password")) and then Shows (Text ("batch_written") & " 2") then
               Stage := 100;
            end if;
         --  The open document's copies with a file attached, with labels A-3 and on, and with a link over its
         --  text to a web address.
         when 100 => Run ("attach_file", 101, Send);
         when 101 .. 103 => Answer ("attach_hint", Pictures & "/notes.txt", 101, 104, Send);
         when 104 .. 106 => Answer ("attach_description_hint", "Notes", 104, 107, Send);
         when 107 .. 109 => Answer ("properties_target_hint", Attached, 107, 110, Send);
         when 110 =>
            if Shows (Text ("attached_saved")) then
               Stage := 111;
            end if;
         when 111 => Run ("set_page_labels", 112, Send);
         when 112 .. 114 => Answer ("labels_hint", "1 A-3", 112, 115, Send);
         when 115 .. 117 => Answer ("properties_target_hint", Labelled, 115, 118, Send);
         when 118 =>
            if Shows (Text ("labels_saved")) then
               Stage := 119;
            end if;
         --  A link to page 1 over an area clicked at two corners, as no text is selected.
         when 119 => Run ("add_link", 130, Send);
         when 130 =>
            if Shows (Text ("link_area_hint")) and then Canvas > 0 then
               Point (Viewer_Desktop.Down, -30, -30, Send);
            end if;
         when 131 =>
            Send := (Pointer => Viewer_Desktop.Up, others => <>);
            Stage := 132;
         when 132 =>
            if Shows (Text ("crop_next")) then
               Point (Viewer_Desktop.Down, 30, 30, Send);
            end if;
         when 133 =>
            --  The second press ends the area and opens the dialog over the page.
            Send := (Pointer => Viewer_Desktop.Up, others => <>);
            Stage := 134;
         when 134 .. 136 => Answer ("link_hint", "1", 134, 137, Send);
         when 137 .. 139 => Answer ("properties_target_hint", Drawn, 137, 140, Send);
         when 140 =>
            if Shows (Text ("link_saved")) then
               Stage := 141;
            end if;
         when 141 => Run ("select_page", 120, Send);
         when 120 => Run ("add_link", 121, Send);
         when 121 .. 123 => Answer ("link_hint", "https://example.org/x", 121, 124, Send);
         when 124 .. 126 => Answer ("properties_target_hint", Linked, 124, 127, Send);
         when 127 =>
            if Shows (Text ("link_saved")) then
               Stage := 50;
            end if;
         --  A new PDF of the pictures folder on A4, the list's second row, opened when made.
         when 50 =>
            if not (for some N of Tree => N.Role = Guikit.Draw.Role_Menu_Item) then
               Send.Key := K.F1;
            elsif Find (Text ("pictures_to_pdf")) = 0 then
               Seek (Tree, Text ("pictures_to_pdf"), Send);
            else
               Send.Activate := Find (Text ("pictures_to_pdf"));
               Stage := 51;
            end if;
         when 51 =>
            if Shows (Text ("pictures_hint")) then
               Stage := 52;
            end if;
         when 52 => Type_In (Pictures, Send, 53);
         when 53 =>
            Send.Key := K.Enter;
            Stage := 54;
         when 54 =>
            if Shows (Text ("pictures_target_hint")) then
               Stage := 55;
            end if;
         when 55 => Type_In (Pictured, Send, 56);
         when 56 =>
            Send.Key := K.Enter;
            Stage := 57;
         when 57 =>
            if Shows (Text ("pictures_paper")) and then Shows (Text ("pictures_a4")) then
               Send.Key := K.Enter;
               Stage := 58;
            end if;
         when 58 =>
            if Shows (Text ("pictures_saved") & " 2") then
               Stage := 74;
            end if;
         when 74 =>
            if Shows (Text ("page") & " 1 / 2") then
               Stage := 59;
            end if;
         --  Its properties: a title and an author given, the subject left, keywords given.
         when 59 =>
            if not (for some N of Tree => N.Role = Guikit.Draw.Role_Menu_Item) then
               Send.Key := K.F1;
            elsif Find (Text ("save_properties")) = 0 then
               Seek (Tree, Text ("save_properties"), Send);
            else
               Send.Activate := Find (Text ("save_properties"));
               Stage := 60;
            end if;
         when 60 =>
            if Shows (Text ("accessible_title_hint")) then
               Stage := 61;
            end if;
         when 61 => Type_In ("Scans", Send, 62);
         when 62 =>
            Send.Key := K.Enter;
            Stage := 63;
         when 63 =>
            if Shows (Text ("properties_author_hint")) then
               Stage := 64;
            end if;
         when 64 => Type_In ("A. Writer", Send, 65);
         when 65 =>
            Send.Key := K.Enter;
            Stage := 66;
         when 66 =>
            if Shows (Text ("properties_subject_hint")) then
               Send.Key := K.Enter;
               Stage := 67;
            end if;
         when 67 =>
            if Shows (Text ("properties_keywords_hint")) then
               Stage := 68;
            end if;
         when 68 => Type_In ("scan, test", Send, 69);
         when 69 =>
            Send.Key := K.Enter;
            Stage := 70;
         when 70 =>
            if Shows (Text ("properties_target_hint")) then
               Stage := 71;
            end if;
         when 71 => Type_In (Described, Send, 72);
         when 72 =>
            Send.Key := K.Enter;
            Stage := 73;
         when 73 =>
            if Shows (Text ("properties_saved")) then
               Send.Stop := True;
               Stage := 90;
            end if;
         --  The second run (D94): a text field and a check box, each over an area clicked at two corners, named,
         --  and saved in a copy of its own.
         when 200 =>
            if Shows (Text ("page") & " 1 / 1") and then Canvas > 0 then
               Stage := 201;
            end if;
         when 201 => Run ("add_text_field", 202, Send);
         when 202 =>
            if Shows (Text ("field_area_hint")) and then Canvas > 0 then
               Point (Viewer_Desktop.Down, -40, -30, Send);
            end if;
         when 203 =>
            Send := (Pointer => Viewer_Desktop.Up, others => <>);
            Stage := 204;
         when 204 =>
            if Shows (Text ("crop_next")) then
               Point (Viewer_Desktop.Down, 40, -10, Send);
            end if;
         when 205 =>
            Send := (Pointer => Viewer_Desktop.Up, others => <>);
            Stage := 206;
         when 206 .. 208 => Answer ("field_name_hint", "Name", 206, 209, Send);
         when 209 .. 211 => Answer ("properties_target_hint", Fielded, 209, 212, Send);
         when 212 =>
            if Shows (Text ("field_saved")) then
               Stage := 213;
            end if;
         when 213 => Run ("add_check_box", 214, Send);
         when 214 =>
            if Shows (Text ("field_area_hint")) and then Canvas > 0 then
               Point (Viewer_Desktop.Down, -40, 20, Send);
            end if;
         when 215 =>
            Send := (Pointer => Viewer_Desktop.Up, others => <>);
            Stage := 216;
         when 216 =>
            if Shows (Text ("crop_next")) then
               Point (Viewer_Desktop.Down, -20, 40, Send);
            end if;
         when 217 =>
            Send := (Pointer => Viewer_Desktop.Up, others => <>);
            Stage := 218;
         when 218 .. 220 => Answer ("field_name_hint", "Agree", 218, 221, Send);
         when 221 .. 223 => Answer ("properties_target_hint", Boxed, 221, 224, Send);
         when 224 =>
            if Shows (Text ("field_saved")) then
               Send.Stop := True;
               Stage := 290;
            end if;
         --  A radio group of two buttons, a drop-down list and a signature field, each in a copy of its own.
         when 228 =>
            if Shows (Text ("page") & " 1 / 1") and then Canvas > 0 then
               Stage := 229;
            end if;
         when 229 => Run ("add_radio_button", 230, Send);
         when 230 .. 233 => Box ("field_area_hint", -60, 30, -40, 50, 230, 234, Send);
         when 234 .. 236 => Answer ("radio_name_hint", "Size", 234, 237, Send);
         when 237 .. 239 => Answer ("radio_choice_hint", "Small", 237, 240, Send);
         when 240 =>
            if Shows (Text ("radio_target_hint")) then
               Send.Key := K.Enter;
               Stage := 241;
            end if;
         when 241 .. 244 => Box ("radio_next_hint", -20, 30, 0, 50, 241, 245, Send);
         when 245 .. 247 => Answer ("radio_choice_hint", "Large", 245, 248, Send);
         when 248 .. 250 => Answer ("radio_target_hint", Radioed, 248, 251, Send);
         when 251 =>
            if Shows (Text ("field_saved")) then
               Stage := 252;
            end if;
         when 252 => Run ("add_drop_down", 253, Send);
         when 253 .. 256 => Box ("field_area_hint", -60, -60, 40, -40, 253, 257, Send);
         when 257 .. 259 => Answer ("field_name_hint", "Colour", 257, 260, Send);
         when 260 .. 262 => Answer ("options_hint", "Red, Green, Blue", 260, 263, Send);
         when 263 .. 265 => Answer ("properties_target_hint", Listed, 263, 266, Send);
         when 266 =>
            if Shows (Text ("field_saved")) then
               Stage := 267;
            end if;
         when 267 => Run ("add_signature_field", 268, Send);
         when 268 .. 271 => Box ("field_area_hint", -60, 60, 40, 80, 268, 272, Send);
         when 272 .. 274 => Answer ("field_name_hint", "Signer", 272, 275, Send);
         when 275 .. 277 => Answer ("properties_target_hint", Signable, 275, 278, Send);
         when 278 =>
            if Shows (Text ("field_saved")) then
               Send.Stop := True;
               Stage := 291;
            end if;
         when others => null;
      end case;
   end Inspect;
   --  A PDF with one page for each text, in Helvetica.
   procedure Write (Path : String; First, Second, Third : String := "") is
      use Ada.Streams.Stream_IO;
      W : Pdflib.Testing.Writer.Writer;
      Output : File_Type;
      Count : constant Positive := (if Third /= "" then 3 elsif Second /= "" then 2 else 1);
      Texts : constant array (1 .. 3) of Ada.Strings.Unbounded.Unbounded_String :=
        [Ada.Strings.Unbounded.To_Unbounded_String (First), Ada.Strings.Unbounded.To_Unbounded_String (Second),
         Ada.Strings.Unbounded.To_Unbounded_String (Third)];
      Kids : constant String :=
        (case Count is when 1 => "10 0 R", when 2 => "10 0 R 12 0 R", when others => "10 0 R 12 0 R 14 0 R");
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [" & Kids & "] /Count" & Count'Image & " >>");
      W.Object (3, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>");
      for I in 1 .. Count loop
         W.Object (8 + 2 * I, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Resources << /Font << /F 3 0 R"
                   & " >> >> /Contents" & Natural'Image (9 + 2 * I) & " 0 R >>");
         W.Stream (9 + 2 * I, "", "BT /F 12 Tf 20 100 Td (" & Ada.Strings.Unbounded.To_String (Texts (I)) & ") Tj ET");
      end loop;
      W.Classic_Xref ("<< /Size" & Natural'Image (10 + 2 * Count) & " /Root 1 0 R >>");
      Create (Output, Out_File, Path);
      Pdflib.Byte_Array'Write (Stream (Output), W.Bytes);
      Close (Output);
   end Write;
   --  The text of page Page of the PDF at Path opened with Password, or "!" when it does not open.
   function Page_Text (Path : String; Page : Positive; Password : String) return String is
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Path));
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Display_Lists.Display_List;
      Extracted : Pdflib.Text.Extracted_Text;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Password => Password, Repair => False);
      if Pdflib."/=" (Result, Pdflib.Success) then
         return "!";
      end if;
      Pdflib.Documents.Set_Standard_Font_Directory (Doc, Root & "share/fonts/urw-base35", Result);
      Pdflib.Display_Lists.Build (List, Doc, Page, Messages, Result);
      Pdflib.Text.Extract (List, Extracted, Messages, Result);
      return Ada.Strings.Fixed.Trim (Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Pdflib.Text.Text (Extracted)),
                                     Ada.Strings.Both);
   end Page_Text;
   --  A PNG Wide by High in one colour, opaque.
   procedure Write_Picture (Path : String; Wide, High : Positive; Red, Blue : Natural) is
      use Ada.Streams.Stream_IO;
      Image : Imagelib.Image := Imagelib.Blank (Wide, High);
      Output : File_Type;
   begin
      for P in 0 .. Wide * High - 1 loop
         Image.Pixels.Replace_Element (4 * P, Imagelib.Byte (Red));
         Image.Pixels.Replace_Element (4 * P + 2, Imagelib.Byte (Blue));
         Image.Pixels.Replace_Element (4 * P + 3, 255);
      end loop;
      Create (Output, Out_File, Path);
      Imagelib.Byte_Array'Write (Stream (Output), Imagelib.Encoding.To_PNG (Image));
      Close (Output);
   end Write_Picture;
   --  An entry of the information dictionary of the PDF at Path, as UTF-8, or "!" when it has none.
   function Property (Path : String; Key : Pdflib.Metadata.Info_Key) return String is
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Path));
      Doc : Pdflib.Documents.Document;
      Info : Pdflib.Metadata.Document_Info;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      if Pdflib."=" (Result, Pdflib.Success) then
         Pdflib.Metadata.Get_Info (Doc, Info, Messages, Result);
      end if;
      if Pdflib."/=" (Result, Pdflib.Success) or else not Info.Texts (Key).Present then
         return "!";
      end if;
      return Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode
        (Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (Info.Texts (Key).Text));
   end Property;
   --  The page count of the PDF at Path, or 0 when it does not open.
   function Pages_Of (Path : String) return Natural is
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Path));
      Doc : Pdflib.Documents.Document;
      Result : Pdflib.Status;
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      return (if Pdflib."=" (Result, Pdflib.Success) then Pdflib.Pages.Count (Doc) else 0);
   end Pages_Of;
   function Opened (Path : String; Doc : in out Pdflib.Documents.Document) return Boolean is
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Path));
      Result : Pdflib.Status;
   begin
      Pdflib.Documents.Open_Memory (Doc, [for C of Data => Pdflib.Byte (Character'Pos (C))],
                                    Pdflib.Limits.Default_Profile, Result, Repair => False);
      return Pdflib."=" (Result, Pdflib.Success);
   end Opened;
   --  The attached files of the PDF at Path, each as its name, its description and whether its bytes are those of
   --  the file at Original; "!" when it does not open.
   function Files_Of (Path, Original : String) return String is
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Attachments.Attachment_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Text : Ada.Strings.Unbounded.Unbounded_String;
      Data : Ada.Strings.Unbounded.Unbounded_String;
      procedure Take (Bytes : Pdflib.Byte_Array) is
      begin
         for B of Bytes loop
            Ada.Strings.Unbounded.Append (Data, Character'Val (B));
         end loop;
      end Take;
      function Decoded (Value : Ada.Strings.Wide_Wide_Unbounded.Unbounded_Wide_Wide_String) return String is
        (Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode
           (Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (Value)));
   begin
      if not Opened (Path, Doc) then
         return "!";
      end if;
      Pdflib.Attachments.Get_Attachments (Doc, List, Messages, Result);
      for I in 1 .. Pdflib.Attachments.Length (List) loop
         Data := Ada.Strings.Unbounded.Null_Unbounded_String;
         Pdflib.Attachments.Read_Attachment (Doc, I, Take'Access, Messages, Result);
         Ada.Strings.Unbounded.Append
           (Text, Decoded (Pdflib.Attachments.Element (List, I).Name) & "|"
            & Decoded (Pdflib.Attachments.Element (List, I).Description) & "|"
            & (if Ada.Strings.Unbounded."=" (Data, Viewer_Files.Read (Original)) then "same" else "other") & ";");
      end loop;
      return Ada.Strings.Unbounded.To_String (Text);
   end Files_Of;
   --  The label of page 1 of the PDF at Path, or "!" when it has none or does not open.
   function Label_Of (Path : String) return String is
      Doc : Pdflib.Documents.Document;
      Label : Ada.Strings.Wide_Wide_Unbounded.Unbounded_Wide_Wide_String;
      Has_Label : Boolean := False;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
   begin
      if Opened (Path, Doc) then
         Pdflib.Navigation.Get_Page_Label (Doc, 1, Label, Has_Label, Messages, Result);
      end if;
      return (if Has_Label then Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode
                (Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (Label)) else "!");
   end Label_Of;
   --  The web addresses of page 1's links in the PDF at Path, and whether each covers the point (25, 104) of the
   --  page's text.
   function Links_Of (Path : String) return String is
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Navigation.Link_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Text : Ada.Strings.Unbounded.Unbounded_String;
   begin
      if Opened (Path, Doc) then
         Pdflib.Navigation.Get_Links (Doc, 1, List, Messages, Result);
         for I in 1 .. Pdflib.Navigation.Length (List) loop
            declare
               L : constant Pdflib.Navigation.Link := Pdflib.Navigation.Element (List, I);
            begin
               Ada.Strings.Unbounded.Append
                 (Text, Ada.Strings.Unbounded.To_String (L.Target.URI)
                  & (if L.Rect.Lower_Left.X <= 25.0 and then L.Rect.Upper_Right.X >= 25.0
                       and then L.Rect.Lower_Left.Y <= 104.0 and then L.Rect.Upper_Right.Y >= 104.0
                     then " over the text" else " elsewhere") & ";");
            end;
         end loop;
      end if;
      return Ada.Strings.Unbounded.To_String (Text);
   end Links_Of;
   --  Page 1's links in the PDF at Path by the pages they go to, each with whether its area is a point or more
   --  each way.
   function Pages_Linked (Path : String) return String is
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Navigation.Link_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Text : Ada.Strings.Unbounded.Unbounded_String;
   begin
      if Opened (Path, Doc) then
         Pdflib.Navigation.Get_Links (Doc, 1, List, Messages, Result);
         for I in 1 .. Pdflib.Navigation.Length (List) loop
            declare
               L : constant Pdflib.Navigation.Link := Pdflib.Navigation.Element (List, I);
            begin
               Ada.Strings.Unbounded.Append
                 (Text, "page" & L.Target.Destination.Page'Image
                  & (if Pdflib.Geometry.Width (L.Rect) >= 1.0 and then Pdflib.Geometry.Height (L.Rect) >= 1.0
                     then " drawn" else " too small") & ";");
            end;
         end loop;
      end if;
      return Ada.Strings.Unbounded.To_String (Text);
   end Pages_Linked;
   --  The form fields of the PDF at Path, each as its name, its kind, its value and the widgets of page 1.
   function Fields_Of (Path : String) return String is
      Doc : Pdflib.Documents.Document;
      Form : Pdflib.Forms.Form_Info;
      Fields : Pdflib.Forms.Field_List;
      Widgets : Pdflib.Forms.Widget_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status;
      Text : Ada.Strings.Unbounded.Unbounded_String;
   begin
      if Opened (Path, Doc) then
         Pdflib.Forms.Get_Fields (Doc, Form, Fields, Messages, Result);
         for I in 1 .. Fields.Length loop
            Ada.Strings.Unbounded.Append
              (Text, Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode
                 (Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (Fields.Element (I).Full_Name))
               & " " & Fields.Element (I).Kind'Image & " "
               & Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode
                 (Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (Fields.Element (I).Value.Text)) & ";");
         end loop;
         Pdflib.Forms.Get_Widgets (Doc, 1, Widgets, Messages, Result);
         Ada.Strings.Unbounded.Append (Text, Widgets.Length'Image);
      end if;
      return Ada.Strings.Unbounded.To_String (Text);
   end Fields_Of;
   function Linearized (Path : String) return Boolean is
     (Ada.Directories.Exists (Path)
      and then Ada.Strings.Unbounded.Index (Viewer_Files.Read (Path), "/Linearized") > 0);
begin
   Ada.Directories.Create_Directory (Folder);
   Ada.Directories.Create_Directory (Folder & "/older");
   Write (Shown, "a needle");
   Write (Folder & "/older/later.pdf", "hay", "more hay", "the Needle");
   Ada.Directories.Create_Directory (Pictures);
   Write_Picture (Pictures & "/b-tall.png", 10, 20, 0, 255);
   Write_Picture (Pictures & "/a-wide.png", 20, 10, 255, 0);
   Write_Picture (Pictures & "/notes.txt", 1, 1, 0, 0);
   Inputs.Append (Shown);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 90,
           "batches of fast web view, watermarked and protected copies, copies with a file, labels and a link, a PDF"
           & " of pictures and a copy with properties"
           & " made" & Stage'Image & Index'Image);
   Assert (Linearized (Target & "/open.pdf") and then Linearized (Target & "/older/later.pdf"),
           "each copy, under its path, laid out for fast web view");
   Assert (Ada.Strings.Fixed.Index (Page_Text (Marked & "/older/later.pdf", 3, ""), "the Needle") > 0
           and then Ada.Strings.Fixed.Index (Page_Text (Marked & "/older/later.pdf", 3, ""), "DRAFT") > 0,
           "each watermarked copy has the text on its pages: " & Page_Text (Marked & "/older/later.pdf", 3, ""));
   Assert (Page_Text (Locked & "/open.pdf", 1, "") = "!"
           and then Page_Text (Locked & "/open.pdf", 1, "open") = "a needle"
           and then Page_Text (Locked & "/older/later.pdf", 1, "open") = "hay",
           "each protected copy opens with its password only");
   Assert (Pages_Of (Pictured) = 2, "a page for each picture, the text file left out");
   Assert (Files_Of (Attached, Pictures & "/notes.txt") = "notes.txt|Notes|same;",
           "the copy has the file attached whole, with its description: "
           & Files_Of (Attached, Pictures & "/notes.txt"));
   Assert (Label_Of (Labelled) = "A-3" and then Label_Of (Shown) = "!",
           "the copy's first page is labelled A-3: " & Label_Of (Labelled));
   Assert (Links_Of (Linked) = "https://example.org/x over the text;",
           "the copy has a link over the selected text: " & Links_Of (Linked));
   Assert (Pages_Linked (Drawn) = "page 1 drawn;", "the copy has a link to page 1 over the area clicked: "
           & Pages_Linked (Drawn));
   Assert (Property (Described, Pdflib.Metadata.Title) = "Scans"
           and then Property (Described, Pdflib.Metadata.Author) = "A. Writer"
           and then Property (Described, Pdflib.Metadata.Keywords) = "scan, test"
           and then Property (Described, Pdflib.Metadata.Subject) = "!"
           and then Property (Pictured, Pdflib.Metadata.Author) = "!",
           "the copy has the properties given, the PDF it was made from none: "
           & Property (Described, Pdflib.Metadata.Author));
   Stage := 200;
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 290,
           "copies with a new text field and a new check box made" & Stage'Image & Index'Image);
   Assert (Fields_Of (Fielded) = "Name TEXT ; 1", "the copy has the new text field on page 1: " & Fields_Of (Fielded));
   Assert (Fields_Of (Boxed) = "Agree BUTTON Off; 1",
           "the copy has the new check box, unchecked: " & Fields_Of (Boxed));
   Index := 0;
   Stage := 228;
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 291,
           "copies with radio buttons, a drop-down list and a signature field made" & Stage'Image & Index'Image);
   Assert (Fields_Of (Radioed) = "Size BUTTON Off; 2", "the copy has one radio group of two buttons: "
           & Fields_Of (Radioed));
   Assert (Fields_Of (Listed) = "Colour CHOICE ; 1", "the copy has the new list: " & Fields_Of (Listed));
   Assert (Fields_Of (Signable) = "Signer SIGNATURE ; 1", "the copy has the new signature field: "
           & Fields_Of (Signable));
   Ada.Directories.Delete_Tree (Pictures);
   Ada.Directories.Delete_Tree (Marked);
   Ada.Directories.Delete_Tree (Locked);
   Ada.Directories.Delete_Tree (Folder);
   Ada.Directories.Delete_Tree (Target);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folders and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      if Ada.Directories.Exists (Pictures) then
         Ada.Directories.Delete_Tree (Pictures);
      end if;
      if Ada.Directories.Exists (Marked) then
         Ada.Directories.Delete_Tree (Marked);
      end if;
      if Ada.Directories.Exists (Locked) then
         Ada.Directories.Delete_Tree (Locked);
      end if;
      if Ada.Directories.Exists (Target) then
         Ada.Directories.Delete_Tree (Target);
      end if;
      raise;
end Batch_Check;
