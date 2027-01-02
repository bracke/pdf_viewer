with Imagelib;
with Viewer_Signature_Art;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Jsonlib.Documents;
with Jsonlib.Parsers;
with Jsonlib.Errors;
with Viewer_Text;
with Ada.Directories;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with AUnit.Assertions; use AUnit.Assertions;
with Viewer_Files;
with Viewer_Settings;
with Viewer_State; use Viewer_State;
with Viewer_Sessions;
with Pdflib;
with Pdflib.Annotation_Copies;
with Pdflib.Annotations;
with Pdflib.Diagnostics;
with Pdflib.Documents;
with Pdflib.Geometry;
with Pdflib.Limits;
with Viewer_Copies;
with Pdflib.Forms;
with Ada.Strings.Wide_Wide_Unbounded;
with Viewer_Page_Files;
with Viewer_Page_Copies;
with Viewer_Outline_Edits;
with Pdflib.Page_Copies;
with Viewer_Trust;
with Viewer_Signatures;
with Attachment_Fixture;
with Pdflib.Testing.Signing;
with Pdflib.Pages;
with Ada.Strings.Fixed;
procedure State_Checks is
   package D renames Ada.Directories;
   package F renames Viewer_Files;
   package Settings renames Viewer_Settings;
   package S renames Viewer_Sessions;
   package Copies renames Pdflib.Annotation_Copies;
   use type Pdflib.Status, Settings.Shortcuts;
   Root : constant String := (if D.Exists ("share/fonts") then "" else "../");
   Temp : constant String := D.Full_Name (".") & "/check-" & F.Random_ID;
   Dir : constant String := Temp & "/private";
   Original : constant String := Temp & "/sample.pdf";
   Renamed : constant String := Temp & "/copy.pdf";
   Output : constant String := Temp & "/out.json";
   MD : constant String := Temp & "/out.md";
   Store, Second : F.Owner;
   Config, Loaded : Settings.Config;
   Value, Old, Again : Snapshot;
   App : S.Controller;
   Code : Pdflib.Status;
   function Inspect (Path : String) return Snapshot is
      Id : S.Session_Id;
      Info : S.Snapshot;
   begin
      S.Open (App, Path, Id, Code);
      while S.Pending (App) > 0 loop
         S.Poll (App);
         delay 0.001;
      end loop;
      Info := S.Inspect (App, Id);
      S.Close (App, Id);
      Assert (Info.Result = Pdflib.Success, "state source");
      return Initial (Info);
   end Inspect;
   --  The state of Path opened with Password through the session, as the viewer has it.
   function Inspect_Locked (Path, Password : String) return Snapshot is
      Id : S.Session_Id;
      Info : S.Snapshot;
      Key : S.Secret;
      Accepted : Boolean;
      procedure Wait is
      begin
         while S.Pending (App) > 0 loop
            S.Poll (App);
            delay 0.001;
         end loop;
      end Wait;
   begin
      S.Open (App, Path, Id, Code);
      Wait;
      Key.Set (Password, Accepted);
      S.Answer (App, Id, Key, Code);
      Wait;
      Info := S.Inspect (App, Id);
      S.Close (App, Id);
      Assert (Info.Result = Pdflib.Success, "locked source " & Info.Result'Image);
      return Initial (Info);
   end Inspect_Locked;

   --  Hold Text as the save key, as the password dialog does.
   procedure Hold_Key (Text : String) is
      Key : S.Secret;
      Accepted : Boolean;
   begin
      Key.Set (Text, Accepted);
      Viewer_Copies.Save_Key.Hold (Key);
      Assert (S.Length (Key) = 0, "the entry is cleared when held");
   end Hold_Key;

   M : Mark := (Kind => Highlight, Body_Text => To_Unbounded_String ("[link](file) <b>"),
                Quote => To_Unbounded_String ("Reader"), others => <>);
   procedure Check_Round_Trip is
   begin
      D.Create_Directory (Temp);
      Assert (F.Acquire (Store, Dir), "writer");
      Assert (not F.Acquire (Second, Dir) and then not F.Writable (Second), "exclusive writer");
      D.Copy_File (Root & "tests/fixtures/basic.pdf", Original);
      D.Copy_File (Original, Renamed);
      S.Start (App, Root & "share/fonts/urw-base35", Code);
      Settings.Remember (Config, Original);
      Config.Bindings (1) := Settings.Bookmark;
      Config.Bindings (35) := Settings.Show_Outline;
      Config.Separate_Cover := False;
      Config.Pen_Color := 1;
      Config.Pen_Width := 8;
      Config.Image_DPI := 600;
      Config.Picture_Resolution := 96;
      Config.Picture_Quality := 90;
      Assert (Settings.Save (Store, Config) and then Settings.Load (Second, Loaded)
              and then Loaded.Recent.First_Element = D.Full_Name (Original) and then Config.Bindings = Loaded.Bindings
              and then not Loaded.Separate_Cover and then Loaded.Pen_Color = 1 and then Loaded.Pen_Width = 8
              and then Loaded.Image_DPI = 600 and then Loaded.Picture_Resolution = 96
              and then Loaded.Picture_Quality = 90,
              "preferences");
      Value := Inspect (Original);
      Assert (Load (Store, Value) = Missing, "initial");
      Value.Place := (1, (15.25, 42.375), 1.875, 270, 2, 1);
      M.Boxes.Append (Viewer_Text.Region'(1, [(1.0, 3.0), (4.0, 4.0), (5.0, 6.0), (2.0, 5.0)]));
      Assert (Put (Value, M) and then Save (Second, Value) = Read_Only, "read-only state");
      Assert (Save (Store, Value) = Ready, "save");
      Acknowledge (Value, 1);
      Old := Value;
      Again := Inspect (Renamed);
      Assert (Load (Second, Again) = Ready and then Again.Entries (1) = Value.Entries (1)
              and then Again.Place = Value.Place, "renamed anchor and geometry");
   end Check_Round_Trip;

   procedure Check_Invalid_Marks is
   begin
      declare
         Invalid : Mark := M;
         Unset : Snapshot;
      begin
         Assert (Save (Store, Unset) = Refused and then Load (Store, Unset) = Failed, "unverified digest");
         Assert (Delete (Second, Value) = Read_Only, "reader cannot delete");
         Assert (not Put (Again, M, 9), "edit outside list");
         Invalid.Body_Text := To_Unbounded_String ([1 .. 4097 => 'n']);
         Assert (not Put (Again, Invalid) and then not Put (Again, Invalid, 1)
                 and then Again.Entries (1) = Old.Entries (1), "reject oversized note atomically");
         Invalid := M;
         Invalid.Boxes (1).Page := 2;
         Assert (not Put (Again, Invalid), "outside page");
         Invalid := M;
         Invalid.Label := To_Unbounded_String ([1 => Character'Val (255)]);
         Assert (not Put (Again, Invalid), "invalid UTF-8 label");
         Invalid := M;
         Invalid.Boxes.Clear;
         Assert (not Put (Again, Invalid), "empty highlight");
      end;
   end Check_Invalid_Marks;

   procedure Check_Exports is
   begin
      Assert (Export (Store, Value, Original, Output & ASCII.NUL & ".json", False, True, True) = Refused
              and then not D.Exists (Output), "embedded null in target");
      Assert (Export (Store, Value, Original, Output, False, False, True) = Ready, "json");
      declare
         JSON : Jsonlib.Documents.Document;
         Error : Jsonlib.Errors.Error_Info;
      begin
         Jsonlib.Parsers.Parse (To_String (F.Read (Output)), JSON, Error);
         Assert (not Jsonlib.Errors.Failed (Error) and then JSON.Length (JSON.Member (JSON.Root, "marks")) = 1
                 and then JSON.As_String (JSON.Member (JSON.Root, "fingerprint")) = Value.Digest, "export parsed");
      end;
      Assert (Export (Store, Value, Original, Output, False, False, True) = Exists, "overwrite");
      Assert (Export (Store, Value, Original, Output, False, True, True) = Ready, "confirmed");
      Assert (Export (Store, Value, Original, Original, False, True, True) = Refused, "source");
      Assert (Export (Store, Value, Original, MD, True, False, True) = Ready
              and then Index (F.Read (MD), "\[link\]") > 0, "escaped markdown");
      Assert (Index (F.Read (MD), "Color 2") > 0, "exported highlight color");
      Assert (Inspect (Original).Digest = Value.Digest, "unchanged source");
   end Check_Exports;

   --  A highlight over two pages becomes one annotation per page; bookmarks have none.
   procedure Check_Markups is
      use type Copies.Markup_Kind;
      use type Pdflib.Geometry.Point;
      Marks : Snapshot;
      H : Mark := (Kind => Highlight, Color => 2, Modified => "2026-12-25 12:34:56", others => <>);
      Items : Copies.Markup_Vectors.Vector;
   begin
      H.Boxes.Append (Viewer_Text.Region'(1, [(1.0, 1.0), (2.0, 1.0), (2.0, 2.0), (1.0, 2.0)]));
      H.Boxes.Append (Viewer_Text.Region'(1, [(3.0, 1.0), (4.0, 1.0), (4.0, 2.0), (3.0, 2.0)]));
      H.Boxes.Append (Viewer_Text.Region'(2, [(1.0, 9.0), (2.0, 9.0), (2.0, 8.0), (1.0, 8.0)]));
      Marks.Entries.Append (H);
      Marks.Entries.Append (Mark'(Kind => Bookmark, others => <>));
      Marks.Entries.Append (Mark'(Kind => Note, Page => 2, Anchor => (5.0, 6.0),
                                  Body_Text => To_Unbounded_String ("n"), others => <>));
      Items := Viewer_Copies.Markups (Marks);
      Assert (Natural (Items.Length) = 3, "two highlight pages and a note");
      Assert (Items (1).Kind = Copies.Highlight and then Items (1).Page = 1
              and then Natural (Items (1).Quads.Length) = 2 and then Items (2).Page = 2
              and then Natural (Items (2).Quads.Length) = 1, "split by page");
      Assert (Items (1).Modified = "20261225123456" and then abs (Items (1).Colour.Blue - 1.0) < 0.001,
              "time and palette colour");
      Assert (Items (3).Kind = Copies.Note and then Items (3).Page = 2 and then Items (3).Anchor = (5.0, 6.0)
              and then Items (3).Modified = "              ", "note without a time");
   end Check_Markups;

   --  An encrypted document's field values or annotation changes (Key) are held in memory: its saved state
   --  leaves them out, and a state file that has them is not loaded.
   procedure Check_Held (Held : Snapshot; Key : String) is
      Locked : Snapshot := Held;
      Path : constant String := Dir & "/" & [Held.Digest'Range => 'e'] & ".json";
      Back : Snapshot;
   begin
      Locked.Digest := [Held.Digest'Range => 'e'];
      Locked.Entries.Clear;
      Back := Locked;
      declare
         R : constant Outcome := Save (Store, Locked);
      begin
         Assert (R = Ready, "protected state saved " & R'Image);
      end;
      declare
         Data : constant String := To_String (F.Read (Path));
         At_Flag : constant Natural := Ada.Strings.Fixed.Index (Data, """encrypted"":true");
      begin
         Assert (Ada.Strings.Fixed.Index (Data, """" & Key & """") = 0, Key & " never written for protected files");
         Assert (At_Flag > 0, "encrypted flag in " & Data);
         Assert (Load (Store, Back) = Ready and then Back.Fields.Is_Empty and then Back.Changes.Is_Empty,
                 "protected state restored without " & Key);
         Assert (F.Write (Path, Data (Data'First .. At_Flag - 1) & """" & Key & """:[],"
                         & Data (At_Flag .. Data'Last), True), "planted " & Key);
         Assert (Load (Store, Back) /= Ready, Key & " in a protected state file refused");
      end;
      Assert (Delete (Store, Locked) = Ready, "forget protected state");
   end Check_Held;

   --  Copies of, and saves into, encrypted and repaired documents (pdflib D52).
   procedure Check_Protected_Copies is separate;

   --  Printing through a fake spooler.
   procedure Check_Printing is separate;
   procedure Check_Print_Layout is separate;
   procedure Check_Compare is separate;
   procedure Check_Folder_Search is separate;
   procedure Check_Batch is separate;
   procedure Check_Media is separate;
   procedure Check_Repaired_Copies is separate;

   --  New documents written from encrypted ones, and copies with new passwords (pdflib D60).
   procedure Check_Encrypted_Writes is separate;
   procedure Check_Stamps_And_Comments is separate;
   procedure Check_Document_Exports is separate;
   procedure Check_Pages_In_Place is separate;
   procedure Check_Page_Moves is separate;
   procedure Check_Blanks_And_Split is separate;
   procedure Check_Key_Files is separate;

   --  The copy carries the marks as annotations; the source stays as it was.
   procedure Check_PDF_Copy is
      Copy : constant String := Temp & "/annotated.pdf";
      Marked : Snapshot := Value;
      function Count (Path : String) return Natural is
         Doc : Pdflib.Documents.Document;
         List : Pdflib.Annotations.Annotation_List;
         Log : Pdflib.Diagnostics.Diagnostic_List;
      begin
         Pdflib.Documents.Open_File (Doc, Path, Pdflib.Limits.Default_Profile, Code, Repair => False);
         Assert (Code = Pdflib.Success, "open " & Path & Code'Image);
         Pdflib.Annotations.Get_Annotations (Doc, 1, List, Log, Code);
         return List.Length;
      end Count;
      Before : constant Natural := Count (Original);
   begin
      Assert (Put (Marked, Mark'(Kind => Note, Page => 1, Anchor => (20.0, 30.0),
                                 Body_Text => To_Unbounded_String ("note"), others => <>)), "note");
      Assert (Viewer_Copies.Save (Store, Marked, Original, Copy, False, True) = Ready, "pdf copy");
      Assert (Count (Copy) = Before + 2, "highlight and note added");
      Assert (Viewer_Copies.Save (Store, Marked, Original, Copy, False, True) = Exists, "pdf overwrite");
      Assert (Viewer_Copies.Save (Store, Marked, Original, Copy, True, True) = Ready, "pdf confirmed");
      Assert (Viewer_Copies.Save (Store, Marked, Original, Original, True, True) = Refused, "never the source");
      Assert (Viewer_Copies.Save (Store, Marked, Original, Temp & "/x.json", True, True) = Refused, "extension");
      Assert (Viewer_Copies.Save (Store, Marked, Original, Copy, True, False) = Refused, "permission");
      Marked := Value;
      Marked.Digest (1) := (if Marked.Digest (1) = '0' then '1' else '0');
      Assert (Viewer_Copies.Save (Store, Marked, Original, Copy, True, True) = Refused, "another file");
      Marked := Value;
      Marked.Entries.Clear;
      Assert (Viewer_Copies.Save (Store, Marked, Original, Copy, True, True) = Refused, "nothing to add");
      Assert (Inspect (Original).Digest = Value.Digest and then Count (Original) = Before, "source unchanged");
      declare
         Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector;
         Filled : constant String := Temp & "/filled.pdf";
         Doc : Pdflib.Documents.Document;
         Widgets : Pdflib.Forms.Widget_List;
         Log : Pdflib.Diagnostics.Diagnostic_List;
      begin
         Fills.Append (Pdflib.Annotation_Copies.Field_Fill'(To_Unbounded_String ("Name"),
                                                            To_Unbounded_String ("Grace")));
         Assert (Viewer_Copies.Save (Store, Marked, Original, Filled, False, True, Fills) = Ready,
                 "form values without marks");
         Pdflib.Documents.Open_File (Doc, Filled, Pdflib.Limits.Default_Profile, Code, Repair => False);
         Pdflib.Forms.Get_Widgets (Doc, 1, Widgets, Log, Code);
         Assert (Code = Pdflib.Success and then Widgets.Length = 1
                 and then Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (Widgets.Element (1).Value.Text)
                   = "Grace", "value in the copy");
         Fills.Clear;
         Fills.Append (Pdflib.Annotation_Copies.Field_Fill'(To_Unbounded_String ("Nobody"),
                                                            To_Unbounded_String ("x")));
         Assert (Viewer_Copies.Save (Store, Marked, Original, Filled, True, True, Fills) = Refused, "unknown field");
      end;
   end Check_PDF_Copy;

   procedure Check_Page_Files is
      Image : constant String := Temp & "/page.png";
      Copy : constant String := Temp & "/unchanged.pdf";
      Page : Pdflib.Pages.Page_Descriptor;
      function Number (Data : String; At_Byte : Positive) return Natural is
        (Character'Pos (Data (At_Byte)) * 2 ** 24 + Character'Pos (Data (At_Byte + 1)) * 2 ** 16
         + Character'Pos (Data (At_Byte + 2)) * 2 ** 8 + Character'Pos (Data (At_Byte + 3)));
      function Near (Pixels : Natural; Points : Long_Float) return Boolean is
        (abs (Long_Float (Pixels) - Points * Viewer_Page_Files.Export_DPI / 72.0) <= 1.0);
   begin
      declare
         Doc : Pdflib.Documents.Document;
         Log : Pdflib.Diagnostics.Diagnostic_List;
      begin
         Pdflib.Documents.Open_File (Doc, Original, Pdflib.Limits.Default_Profile, Code, Repair => False);
         Pdflib.Pages.Get (Doc, 1, Page, Log, Code);
         Assert (Code = Pdflib.Success, "page size");
      end;
      Assert (Viewer_Page_Files.Save_Page (Store, Value, Original, Image, 1, False, True) = Ready, "png page");
      declare
         Data : constant String := To_String (F.Read (Image, 64 * 1_048_576));
      begin
         Assert (Data'Length > 33 and then Data (1 .. 8) = Character'Val (137) & "PNG" & ASCII.CR & ASCII.LF
                 & Character'Val (26) & ASCII.LF, "png signature");
         Assert (Near (Number (Data, 17), Page.Width) and then Near (Number (Data, 21), Page.Height),
                 "png at the export resolution");
      end;
      Assert (Viewer_Page_Files.Save_Page (Store, Value, Original, Image, 1, False, True) = Exists, "png overwrite");
      Assert (Viewer_Page_Files.Save_Page (Store, Value, Original, Image, 1, True, True) = Ready, "png confirmed");
      Assert (Viewer_Page_Files.Save_Page (Store, Value, Original, Image, 99, True, True) = Refused, "missing page");
      Assert (Viewer_Page_Files.Save_Page (Store, Value, Original, Temp & "/p.pdf", 1, True, True) = Refused,
              "png extension");
      Assert (Viewer_Page_Files.Save_Page (Store, Value, Original, Image, 1, True, False) = Refused, "png permission");
      Assert (Viewer_Page_Files.Save_As (Store, Value, Original, Copy, False) = Ready, "save as");
      Assert (F.Read (Copy, 64 * 1_048_576) = F.Read (Original, 64 * 1_048_576), "unchanged copy");
      Assert (Viewer_Page_Files.Save_As (Store, Value, Original, Copy, False) = Exists, "save as overwrite");
      Assert (Viewer_Page_Files.Save_As (Store, Value, Original, Original, True) = Refused, "save as source");
      Assert (Viewer_Page_Files.Save_As (Store, Value, Original, Temp & "/c.png", True) = Refused, "save as extension");
      declare
         Other : Snapshot := Value;
      begin
         Other.Digest (1) := (if Other.Digest (1) = '0' then '1' else '0');
         Assert (Viewer_Page_Files.Save_As (Store, Other, Original, Copy, True) = Refused, "save as another file");
         Other := Value;
         Other.Encrypted := True;
         --  An encrypted document's page image is written since pdflib D60 (Check_Encrypted_Writes).
         Assert (Viewer_Page_Files.Save_Page (Store, Other, Original, Image, 1, True, True) = Ready,
                 "png of a document marked encrypted");
      end;
      Assert (Viewer_Page_Files.Resolution (612.0, 792.0) = Viewer_Page_Files.Export_DPI, "letter at full resolution");
      Assert (Viewer_Page_Files.Resolution (14_400.0, 14_400.0) * 200.0 <= Long_Float (4_096 + 1)
              and then Viewer_Page_Files.Resolution (14_400.0, 14_400.0) > 0.0, "huge page fits the pixel cap");
      Assert (Viewer_Page_Files.Resolution (0.0, 10.0) = 0.0, "no area");
   end Check_Page_Files;

   --  An attachment is saved decoded, only under its own extension and with permission.
   procedure Check_Attachment_Files is
      Source : constant String := Temp & "/attached.pdf";
      Saved : constant String := Temp & "/notes.txt";
      Data : constant Pdflib.Byte_Array := Attachment_Fixture.Bytes;
      Attached : Snapshot;
   begin
      Assert (F.Write (Source, [for B of Data => Character'Val (B)]), "attachment source");
      Attached := Inspect (Source);
      Assert (Viewer_Page_Files.Save_Attachment (Store, Attached, Source, Saved, 1, "txt", False, True) = Ready
              and then F.Read (Saved) = "Hello", "saved attachment");
      Assert (Viewer_Page_Files.Save_Attachment (Store, Attached, Source, Saved, 1, "txt", False, True) = Exists,
              "attachment overwrite");
      Assert (Viewer_Page_Files.Save_Attachment (Store, Attached, Source, Temp & "/notes.sh", 1, "txt", True, True)
              = Refused, "attachment extension");
      Assert (Viewer_Page_Files.Save_Attachment (Store, Attached, Source, Temp & "/x.pdf", 2, "pdf", True, True)
              = Refused and then D.Exists (Temp & "/x.pdf") = False, "external file");
      Assert (Viewer_Page_Files.Save_Attachment (Store, Attached, Source, Saved, 1, "txt", True, False) = Refused,
              "attachment permission");
      Assert (Viewer_Page_Files.Save_Attachment (Store, Attached, Source, Temp & "/pin.bin", 3, "bin", False, True)
              = Ready and then F.Read (Temp & "/pin.bin") = "PIN", "page attachment");
   end Check_Attachment_Files;

   --  Trusted certificates are kept by content in the private folder and forgotten together.
   procedure Check_Trusted is
      use Pdflib.Testing.Signing;
      function Text (Data : Pdflib.Byte_Array) return String is ([for B of Data => Character'Val (B)]);
      Anchors : Viewer_Signatures.Anchor_Lists.Vector;
   begin
      Assert (Viewer_Trust.Load (Store).Is_Empty, "nothing trusted");
      Assert (F.Write (Temp & "/root.der", Text (Certificate (Pdflib.Testing.Signing.Root)))
              and then F.Write (Temp & "/other.cer", Text (Certificate (Other_Root)))
              and then F.Write (Temp & "/junk.pem", "junk"), "certificate files");
      Assert (Viewer_Trust.Add (Store, Temp & "/root.der", Anchors) = Ready and then Natural (Anchors.Length) = 1,
              "trusted root");
      Assert (Viewer_Trust.Add (Store, Temp & "/root.der", Anchors) = Ready and then Natural (Anchors.Length) = 1,
              "same certificate once");
      Assert (Viewer_Trust.Add (Store, Temp & "/other.cer", Anchors) = Ready and then Natural (Anchors.Length) = 2,
              "second certificate");
      Assert (Viewer_Trust.Add (Store, Temp & "/junk.pem", Anchors) = Refused and then Natural (Anchors.Length) = 2,
              "not a certificate");
      Assert (Viewer_Trust.Add (Store, Temp & "/missing.der", Anchors) = Refused, "missing file");
      Assert (Natural (Viewer_Trust.Load (Store).Length) = 2, "kept after the file");
      declare
         Root_Summary : constant Viewer_Trust.Summary :=
           Viewer_Trust.Describe (Certificate (Pdflib.Testing.Signing.Root));
         Signer_Summary : constant Viewer_Trust.Summary := Viewer_Trust.Describe (Certificate (Signer));
      begin
         Assert (To_String (Root_Summary.Subject) = "Pdflib Test Root" and then Root_Summary.Expires (1) in '1' .. '9'
                 and then (for all C of Root_Summary.Fingerprint => C in '0' .. '9' | 'a' .. 'f'), "root summary");
         Assert (To_String (Signer_Summary.Issuer) = "Pdflib Test Root", "signer issuer");
         Assert (Length (Viewer_Trust.Describe ([1 .. 3 => 0]).Subject) = 0, "undecodable summary");
      end;
      Assert (Viewer_Trust.Remove (Store, Certificate (Other_Root), Anchors) = Ready
              and then Natural (Anchors.Length) = 1
              and then Pdflib."=" (Anchors (1), Certificate (Pdflib.Testing.Signing.Root)),
              "one removed");
      Assert (Viewer_Trust.Forget (Store) = Ready and then Viewer_Trust.Load (Store).Is_Empty, "forgotten");
   end Check_Trusted;

   --  Entered form values: limits, protected files, and a save and restore.
   procedure Check_Field_Values is
   begin
      Value := Inspect (Original);
      declare
         Filled : Snapshot := Value;
         Back : Snapshot := Value;
      begin
         Assert (Put_Field (Filled, "Name", "Grace") and then Put_Field (Filled, "Name", "Ada Grace")
                 and then Put_Field (Filled, "Agree", "Yes") and then Natural (Filled.Fields.Length) = 2
                 and then Filled.Fields (1).Value = "Ada Grace", "entered values");
         Assert (not Put_Field (Filled, "", "x")
                 and then not Put_Field (Filled, "Bad", [1 => Character'Val (16#FF#)])
                 and then not Put_Field (Filled, "Long", [1 .. 4097 => 'v']), "invalid values refused");
         declare
            Full : Snapshot := Filled;
            Locked : Snapshot := Filled;
         begin
            for I in 3 .. Most_Fields loop
               Assert (Put_Field (Full, "F" & I'Image, "v"), "room for values");
            end loop;
            Assert (not Put_Field (Full, "One more", "v") and then Put_Field (Full, "Name", "kept"), "value cap");
            Locked.Fields.Clear;
            Locked.Encrypted := True;
            Assert (Put_Field (Locked, "Name", "x") and then Natural (Locked.Fields.Length) = 1,
                    "held for protected files");
            Check_Held (Locked, "fields");
         end;
         Assert (Save (Store, Filled) = Ready and then Load (Store, Back) = Ready
                 and then Field_Values."=" (Back.Fields, Filled.Fields), "entered values restored");
         Assert (Delete (Store, Filled) = Ready, "forget entered values");
      end;
   end Check_Field_Values;

   --  Ink, a text box and a black arrow become ink, free text and line annotations.
   procedure Check_Converted (Items : Copies.Markup_Vectors.Vector) is
      use type Copies.Markup_Kind;
   begin
      Assert (Natural (Items.Length) = 3 and then Items (3).Kind = Copies.Line and then Items (3).Arrow
              and then abs (Items (3).Line_Width - 8.0) < 0.001 and then abs (Items (3).Line_End.Y - 25.0) < 0.001
              and then abs (Items (3).Colour.Red - 32.0 / 255.0) < 0.001, "an arrow as a line annotation");
      Assert (Items (1).Kind = Copies.Ink
              and then Natural (Items (1).Strokes (1).Length) = 3 and then Items (2).Kind = Copies.Free_Text
              and then abs (Items (2).Box.Upper_Right.Y - 25.0) < 0.001 and then Items (2).Contents = "Hi",
              "drawings as annotations");
   end Check_Converted;

   --  Malformed drawings are refused and leave the state as it was.
   procedure Check_Refused (Drawn : in out Snapshot; Ink_Mark, Box_Mark : Mark) is
      Bad : Mark := Box_Mark;
      Before : constant Natural := Drawn.Entries.Last_Index;
   begin
      Bad.Strokes (1) (2) := (10.5, 30.0);
      Assert (not Put (Drawn, Bad), "a box without width");
      Bad := Ink_Mark;
      Bad.Strokes (1).Delete_Last (2);
      Assert (not Put (Drawn, Bad), "a stroke of one point");
      Bad := (Kind => Note, Strokes => Box_Mark.Strokes, others => <>);
      Assert (not Put (Drawn, Bad), "strokes only on drawings");
      Bad := Ink_Mark;
      for I in 1 .. Most_Strokes loop
         Bad.Strokes.Append (Box_Mark.Strokes (1));
      end loop;
      Assert (not Put (Drawn, Bad) and then Drawn.Entries.Last_Index = Before, "too many strokes");
   end Check_Refused;

   --  Drawings are kept with their strokes, refused when malformed, and become ink, square, circle and free text.
   procedure Check_Drawings is
      Drawn : Snapshot := Inspect (Original);
      Back : Snapshot := Drawn;
      Line : Point_Lists.Vector;
      Ink_Mark : Mark := (Kind => Ink, Color => 3, others => <>);
      Box_Mark : Mark := (Kind => Text_Box, Body_Text => To_Unbounded_String ("Hi"), others => <>);
      Bad : Mark;
   begin
      Line.Append (Pdflib.Geometry.Point'(10.0, 10.0));
      Line.Append (Pdflib.Geometry.Point'(20.0, 25.0));
      Line.Append (Pdflib.Geometry.Point'(30.0, 12.0));
      Ink_Mark.Strokes.Append (Line);
      Line.Delete_Last;
      Box_Mark.Strokes.Append (Line);
      Assert (Put (Drawn, Ink_Mark) and then Put (Drawn, Box_Mark), "drawings kept");
      Bad := (Kind => Arrow, Color => 5, Width => 8, Strokes => Box_Mark.Strokes, others => <>);
      Assert (Put (Drawn, Bad), "an arrow kept");
      Check_Refused (Drawn, Ink_Mark, Box_Mark);
      Assert (Save (Store, Drawn) = Ready and then Load (Store, Back) = Ready
              and then Stroke_Lists."=" (Back.Entries (1).Strokes, Ink_Mark.Strokes)
              and then Back.Entries (2).Kind = Text_Box
              and then Stroke_Lists."=" (Back.Entries (2).Strokes, Box_Mark.Strokes)
              and then Back.Entries (3).Kind = Arrow and then Back.Entries (3).Width = 8
              and then Back.Entries (3).Color = 5, "drawings restored");
      Check_Converted (Viewer_Copies.Markups (Drawn));
      Assert (Delete (Store, Drawn) = Ready, "forget drawings");
   end Check_Drawings;

   --  A polygon needs three corners and a stamp its text; both survive a save and convert to their annotations.
   procedure Check_Shapes is
      use type Copies.Markup_Kind;
      Drawn : Snapshot := Inspect (Original);
      Back : Snapshot := Drawn;
      Corners : Point_Lists.Vector;
      Shape : Mark := (Kind => Polygon, others => <>);
      Seal : Mark := (Kind => Stamp, others => <>);
   begin
      Corners.Append (Pdflib.Geometry.Point'(10.0, 10.0));
      Corners.Append (Pdflib.Geometry.Point'(60.0, 10.0));
      Shape.Strokes.Append (Corners);
      Seal.Strokes.Append (Corners);
      Seal.Strokes (1) (2) := (60.0, 40.0);
      Assert (not Put (Drawn, Shape) and then not Put (Drawn, Seal), "two corners and an empty stamp refused");
      Shape.Strokes (1).Append (Pdflib.Geometry.Point'(30.0, 40.0));
      Seal.Body_Text := To_Unbounded_String ("Draft");
      Assert (Put (Drawn, Shape) and then Put (Drawn, Seal), "a triangle and a stamp kept");
      Assert (Save (Store, Drawn) = Ready and then Load (Store, Back) = Ready and then Back.Entries (1).Kind = Polygon
              and then Back.Entries (1).Strokes (1).Last_Index = 3 and then Back.Entries (2).Kind = Stamp,
              "shapes restored");
      declare
         Items : constant Copies.Markup_Vectors.Vector := Viewer_Copies.Markups (Drawn);
      begin
         Assert (Items (1).Kind = Copies.Polygon and then Items (1).Strokes (1).Last_Index = 3
                 and then Items (2).Kind = Copies.Stamp
                 and then To_String (Items (2).Contents) = "Draft" and then Length (Items (2).Stamp_Name) = 0,
                 "converted to a polygon and a stamp");
      end;
      declare
         Approved : Viewer_Copies.Text_Sets.Set;
      begin
         Approved.Include ("GODKENDT");
         Viewer_Copies.Name_Approved (Approved);
         Seal.Body_Text := To_Unbounded_String ("GODKENDT");
         Assert (Put (Drawn, Seal), "a translated default stamp kept");
         Assert (To_String (Viewer_Copies.Markups (Drawn) (3).Stamp_Name) = "Approved",
                 "a translated default stamp is the Approved stamp");
         Viewer_Copies.Name_Approved (Viewer_Copies.Text_Sets.Empty_Set);
      end;
      Assert (Delete (Store, Drawn) = Ready, "forget shapes");
   end Check_Shapes;

   --  A signature picture needs its path; its opacity survives a save, and it converts to a stamp of its picture,
   --  read when the copy is written. With its file gone, converting stops with Picture_Missing.
   procedure Check_Pictures is
      use type Copies.Markup_Kind;
      Drawn : Snapshot := Inspect (Original);
      Back : Snapshot := Drawn;
      Corners : Point_Lists.Vector;
      Sign : Mark := (Kind => Picture, Opacity => 60, others => <>);
      File : constant String := Temp & "/sign.png";
   begin
      Corners.Append (Pdflib.Geometry.Point'(10.0, 10.0));
      Corners.Append (Pdflib.Geometry.Point'(160.0, 85.0));
      Sign.Strokes.Append (Corners);
      Assert (not Put (Drawn, Sign), "a picture without its path refused");
      Sign.Body_Text := To_Unbounded_String (File);
      Sign.Label := To_Unbounded_String ("Signature");
      Assert (Viewer_Files.Write (File, "picture bytes", Replace => True), "the picture file written");
      Assert (Put (Drawn, Sign), "a picture kept");
      Assert (Save (Store, Drawn) = Ready and then Load (Store, Back) = Ready and then Back.Entries (1).Kind = Picture
              and then Back.Entries (1).Opacity = 60 and then Back.Entries (1).Body_Text = Sign.Body_Text,
              "the picture restored with its opacity");
      declare
         Items : constant Copies.Markup_Vectors.Vector := Viewer_Copies.Markups (Drawn);
      begin
         Assert (Items (1).Kind = Copies.Stamp and then To_String (Items (1).Picture) = "picture bytes"
                 and then To_String (Items (1).Contents) = "Signature" and then abs (Items (1).Opacity - 0.6) < 0.001
                 and then abs (Items (1).Box.Upper_Right.X - 160.0) < 0.001,
                 "converted to a stamp of the picture, faded, in its box");
      end;
      Ada.Directories.Delete_File (File);
      begin
         declare
            Items : constant Copies.Markup_Vectors.Vector := Viewer_Copies.Markups (Drawn) with Unreferenced;
         begin
            Assert (False, "converted without the picture's file");
         end;
      exception
         when Viewer_Copies.Picture_Missing => null;  --  AQ: the failure this check expects.
      end;
      Assert (Delete (Store, Drawn) = Ready, "forget pictures");
   end Check_Pictures;

   --  A reply is a note answering an earlier note of its page or one of the document's annotations; it goes
   --  after its note's thread, survives a save, becomes a reply in copies, and goes with its note.
   procedure Check_Replies is
      use type Copies.Markup_Kind;
      Talk : Snapshot := Inspect (Original);
      Back : Snapshot := Talk;
      Question : constant Mark := (Kind => Note, Page => 1, Anchor => (20.0, 40.0),
                                   Body_Text => To_Unbounded_String ("Question"), others => <>);
      Other : constant Mark := (Question with delta Body_Text => To_Unbounded_String ("Other"));
      Marked : Mark := (Kind => Highlight, Page => 1, others => <>);
      --  The id of Talk's mark at I, copied, so that no reference into Talk is held while Put changes it.
      function Id_Of (I : Positive) return String is (Talk.Entries (I).Id);
      function Answer (Text : String; To : String) return Mark is
        ((Question with delta Body_Text => To_Unbounded_String (Text), Reply_To => To));
   begin
      Marked.Boxes.Append (Viewer_Text.Region'(1, [(10.0, 10.0), (50.0, 10.0), (50.0, 20.0), (10.0, 20.0)]));
      Assert (Put (Talk, Question) and then Put (Talk, Other) and then Put (Talk, Marked), "two notes and a highlight");
      Assert (not Put (Talk, Answer ("No one", [1 .. 32 => '0'])), "a reply to no mark refused");
      Assert (not Put (Talk, Answer ("Marked", Id_Of (3))), "a reply to a highlight refused");
      Assert (not Put (Talk, (Answer ("Elsewhere", Id_Of (1)) with delta Page => 2)),
              "a reply on another page refused");
      Assert (not Put (Talk, (Answer ("Both", Id_Of (1)) with delta Reply_To_Annotation => 1)),
              "a reply to two refused");
      Assert (not Put (Talk, (Marked with delta Reply_To_Annotation => 1)), "a highlight as a reply refused");
      Assert (Put (Talk, Answer ("Answer", Id_Of (1))), "a reply kept");
      Assert (Talk.Entries (2).Body_Text = To_Unbounded_String ("Answer"), "the reply right after its note");
      Assert (Put (Talk, Answer ("Thanks", Id_Of (2)))
              and then Put (Talk, Answer ("More", Id_Of (1))),
              "replies to the reply and to the note kept");
      Assert (To_String (Talk.Entries (3).Body_Text) = "Thanks" and then To_String (Talk.Entries (4).Body_Text) = "More"
              and then To_String (Talk.Entries (5).Body_Text) = "Other", "replies after the whole thread");
      Assert (Put (Talk, (Question with delta Body_Text => To_Unbounded_String ("On theirs"),
                                             Reply_To_Annotation => 2)),
              "a reply to the document's annotation kept");
      Assert (Save (Store, Talk) = Ready and then Load (Store, Back) = Ready
              and then Back.Entries (2).Reply_To = Talk.Entries (1).Id
              and then Back.Entries (Back.Entries.Last_Index).Reply_To_Annotation = 2, "replies restored");
      Acknowledge (Talk, Talk.Revision);
      declare
         Items : constant Copies.Markup_Vectors.Vector := Viewer_Copies.Markups (Talk);
      begin
         Assert (Items (1).Kind = Copies.Note and then Items (1).Reply_To = 0 and then Items (2).Reply_To = 1
                 and then Items (3).Reply_To = 2 and then Items (4).Reply_To = 1 and then Items (5).Reply_To = 0
                 and then Items (Items.Last_Index).Reply_To_Annotation = 2, "copies keep the thread");
      end;
      --  A review status is a reply carrying it; a note that answers nothing cannot carry one.
      Assert (not Put (Talk, (Question with delta State => Pdflib.Annotations.Accepted)),
              "a status on a note that answers nothing refused");
      Assert (Put (Talk, (Answer ("Accepted", Id_Of (1)) with delta State => Pdflib.Annotations.Accepted))
              and then Put (Talk, (Question with delta Body_Text => To_Unbounded_String ("Done"),
                                                       Reply_To_Annotation => 2,
                                                       State => Pdflib.Annotations.Completed)),
              "statuses on a note and on the document's annotation kept");
      declare
         use type Pdflib.Annotations.Review_State;
         Items : constant Copies.Markup_Vectors.Vector := Viewer_Copies.Markups (Talk);
         --  How many of Talk's marks carry State.
         function Count (State : Pdflib.Annotations.Review_State) return Natural is
           ([for M of Talk.Entries => (if M.State = State then 1 else 0)]'Reduce ("+", 0));
         Accepted, Completed : Natural := 0;
      begin
         Assert (Count (Pdflib.Annotations.Accepted) = 1 and then Count (Pdflib.Annotations.Completed) = 1,
                 "one status of each kind");
         declare
            Saved : constant Outcome := Save (Store, Talk);
            Loaded : constant Outcome := Load (Store, Back);
            Seen : Unbounded_String;
         begin
            for M of Back.Entries loop
               Append (Seen, " " & M.State'Image);
            end loop;
            Assert (Saved = Ready and then Loaded = Ready
                    and then Back.Entries.Last_Index = Talk.Entries.Last_Index
                    and then (for all I in 1 .. Talk.Entries.Last_Index
                              => Back.Entries (I).State = Talk.Entries (I).State),
                    "statuses restored: " & Saved'Image & " " & Loaded'Image & Talk.Entries.Last_Index'Image
                    & To_String (Seen));
            Acknowledge (Talk, Talk.Revision);
         end;
         for I in 1 .. Items.Last_Index loop
            if Items (I).State = Pdflib.Annotations.Accepted and then Items (I).Reply_To = 1 then
               Accepted := Accepted + 1;
            elsif Items (I).State = Pdflib.Annotations.Completed and then Items (I).Reply_To_Annotation = 2 then
               Completed := Completed + 1;
            else
               Assert (Items (I).State = Pdflib.Annotations.No_State, "no other status in copies");
            end if;
         end loop;
         Assert (Accepted = 1 and then Completed = 1, "copies keep the statuses");
      end;
      Assert (Put_Change (Talk, (Page => 1, Position => 2, Removed => True, others => <>)),
              "the document's annotation removed in copies");
      Assert ((for all Item of Viewer_Copies.Markups (Talk)
               => Pdflib.Annotations."=" (Item.State, Pdflib.Annotations.Accepted)
                  or else Pdflib.Annotations."=" (Item.State, Pdflib.Annotations.No_State)),
              "a status on a removed annotation left out of copies");
      Assert (Viewer_Copies.Markups (Talk) (Viewer_Copies.Markups (Talk).Last_Index).Reply_To_Annotation = 0,
              "a reply to a removed annotation stands alone in copies");
      --  A note's icon (pdflib D93) is kept, saved and written to copies; Other_Icon has no name to write.
      declare
         Keyed : Mark := Talk.Entries (1);
         Kept : Snapshot := Talk;
      begin
         Keyed.Icon := Pdflib.Annotations.Key;
         Assert (Put (Talk, Keyed, 1), "a note given the key icon");
         Assert (not Put (Talk, (Keyed with delta Icon => Pdflib.Annotations.Other_Icon), 1),
                 "a note without an icon name refused");
         Assert (Save (Store, Talk) = Ready and then Load (Store, Kept) = Ready
                 and then Pdflib.Annotations."=" (Kept.Entries (1).Icon, Pdflib.Annotations.Key)
                 and then Pdflib.Annotations."=" (Kept.Entries (2).Icon, Pdflib.Annotations.Comment),
                 "icons restored");
         Acknowledge (Talk, Talk.Revision);
         Assert (Pdflib.Annotations."=" (Viewer_Copies.Markups (Talk) (1).Icon, Pdflib.Annotations.Key)
                 and then Pdflib.Annotations."=" (Viewer_Copies.Markups (Talk) (2).Icon, Pdflib.Annotations.Comment),
                 "copies keep the icons");
      end;
      Remove (Talk, 1);
      Assert (Talk.Entries.Last_Index = 4 and then To_String (Talk.Entries (1).Body_Text) = "Other",
              "a note goes with its replies");
      Assert (Delete (Store, Talk) = Ready, "forget replies");
   end Check_Replies;

   --  A typed signature is SVG text, refused when empty, too long or holding control characters; a drawn one is
   --  the strokes' SVG in their box; both decode to pictures.
   procedure Check_Signature_Art is
      Drawing : Point_Lists.Vector;
      Inks : Marks.Vector;
      Ink_Mark : Mark := (Kind => Ink, Page => 1, Color => 5, Width => 2, others => <>);
      Picture_Of : Imagelib.Image;
      Outcome : Imagelib.Outcome;
      function Has (Text, Part : String) return Boolean is (Ada.Strings.Fixed.Index (Text, Part) > 0);
      function Opaque (Image : Imagelib.Image) return Natural is
         Count : Natural := 0;
      begin
         for I in 0 .. Natural (Image.Pixels.Length) / 4 - 1 loop
            if Natural (Imagelib.Byte_Vectors.Element (Image.Pixels, 4 * I + 3)) > 128 then
               Count := Count + 1;
            end if;
         end loop;
         return Count;
      end Opaque;
      Typed : constant String := Viewer_Signature_Art.Typed ("Ada <&> Lovelace");
   begin
      Assert (Has (Typed, "<text") and then Has (Typed, "Ada &lt;&amp;&gt; Lovelace"), "a typed name, escaped");
      Assert (Viewer_Signature_Art.Typed ("") = "" and then Viewer_Signature_Art.Typed ([1 .. 65 => 'a']) = ""
              and then Viewer_Signature_Art.Typed ("A" & Character'Val (10) & "B") = ""
              and then Viewer_Signature_Art.Typed ([1 .. 64 => 'a']) /= "", "typed names refused and kept");
      Drawing.Append (Pdflib.Geometry.Point'(100.0, 200.0));
      Drawing.Append (Pdflib.Geometry.Point'(160.0, 220.0));
      Ink_Mark.Strokes.Append (Drawing);
      Inks.Append (Ink_Mark);
      Ink_Mark.Strokes (1) := Point_Lists.To_Vector (Pdflib.Geometry.Point'(130.0, 230.0), 1);
      Inks.Append (Ink_Mark);
      declare
         Art : constant Viewer_Signature_Art.Drawing := Viewer_Signature_Art.Drawn (Inks);
         SVG : constant String := To_String (Art.SVG);
      begin
         Assert (abs (Art.Box.Lower_Left.X - 98.0) < 0.01 and then abs (Art.Box.Upper_Right.Y - 232.0) < 0.01,
                 "the box around the strokes, widened by half a line and a point");
         Assert (Ada.Strings.Fixed.Count (SVG, "<path") = 2 and then Has (SVG, "stroke=""#202020"""),
                 "each stroke a path in its colour");
         Imagelib.Decode ([for C of SVG => Imagelib.Byte (Character'Pos (C))], Picture_Of, Outcome);
         Assert (Imagelib."=" (Outcome, Imagelib.Decoded) and then Picture_Of.Width = 256
                 and then Picture_Of.Height = 136 and then Opaque (Picture_Of) > 100,
                 "the drawing decodes four times finer than its box" & Picture_Of.Width'Image);
      end;
      Assert (Viewer_Signature_Art.Drawn (Marks.Empty_Vector).SVG = Null_Unbounded_String, "nothing drawn");
      Imagelib.Decode ([for C of Typed => Imagelib.Byte (Character'Pos (C))], Picture_Of, Outcome);
      Assert (Imagelib."=" (Outcome, Imagelib.Decoded) and then Opaque (Picture_Of) > 100,
              "the typed name decodes to a picture with its letters");
   end Check_Signature_Art;

   --  Crop runs: kept, refused out of order, beyond the pages or too small, saved and restored, and from pages.
   procedure Check_Crops is
      Cropped : Snapshot := Inspect (Original);
      Back : Snapshot := Cropped;
      Box : constant Pdflib.Geometry.Rectangle := ((10.0, 20.0), (60.0, 90.0));
      Runs : Page_Crops.Vector;
      Pages : Pdflib.Page_Copies.Choice_Vectors.Vector;
   begin
      Runs.Append (Page_Crop'(First => 1, Last => Cropped.Pages, Box => Box));
      Assert (Put_Crops (Cropped, Runs) and then Cropped.Revision = 1, "a crop run kept");
      Assert (Put_Crops (Cropped, Runs) and then Cropped.Revision = 1, "the same crops are no change");
      Assert (not Put_Crops (Cropped, [(First => 1, Last => Cropped.Pages + 1, Box => Box)])
              and then not Put_Crops (Cropped, [(First => 1, Last => 1, Box => ((0.0, 0.0), (0.5, 9.0)))])
              and then not Put_Crops (Cropped, [(First => 1, Last => 1, Box => Box),
                                                (First => 1, Last => 1, Box => Box)])
              and then not Put_Crops (Cropped, [(First => 1, Last => 1, Box => ((0.0, 0.0), (2.0E10, 9.0)))]),
              "invalid crops refused");
      Assert (Save (Store, Cropped) = Ready and then Load (Store, Back) = Ready
              and then Page_Crops."=" (Back.Crops, Runs), "crops restored");
      Pages := Viewer_Page_Copies.Pages_Of (Runs);
      Assert (Natural (Pages.Length) = Cropped.Pages and then Pages (1).Cropped
              and then Page_Crops."=" (Viewer_Page_Copies.Runs (Pages), Runs), "one run for every page");
      Assert (Delete (Store, Cropped) = Ready, "forget crops");
   end Check_Crops;

   --  The text change and then the change before it undone, and both redone.
   procedure Check_Change_Undo (Changed : in out Snapshot) is
   begin
      Assert (Undo (Changed) and then Ada.Strings.Unbounded."=" (Changed.Changes (2).Body_Text, "new text")
              and then Undo (Changed) and then Change_Index (Changed, 1, 3) = 0
              and then Redo (Changed) and then Redo (Changed)
              and then Ada.Strings.Unbounded."=" (Changed.Changes (2).Body_Text, "newer text"),
              "annotation changes undone and redone");
   end Check_Change_Undo;

   --  Changes to the document's own annotations: replace, forget, limits, protected files, save and restore.
   procedure Check_Annotation_Changes is
      Changed : Snapshot := Inspect (Original);
      Back : Snapshot := Changed;
      Gone : constant Annotation_Change :=
        (Page => 1, Position => 2, Removed => True, Bounds => ((10.0, 10.0), (50.0, 40.0)), others => <>);
      Text : Annotation_Change := (Page => 1, Position => 3, Retexted => True, others => <>);
   begin
      Text.Body_Text := Ada.Strings.Unbounded.To_Unbounded_String ("new text");
      Assert (Put_Change (Changed, Gone) and then Put_Change (Changed, Text) and then Change_Index (Changed, 1, 3) = 2
              and then Change_Index (Changed, 1, 4) = 0, "two changes kept");
      Text.Body_Text := Ada.Strings.Unbounded.To_Unbounded_String ("newer text");
      Assert (Put_Change (Changed, Text) and then Natural (Changed.Changes.Length) = 2
              and then Ada.Strings.Unbounded."=" (Changed.Changes (2).Body_Text, "newer text"), "a change replaced");
      Check_Change_Undo (Changed);
      Assert (not Put_Change (Changed, (Text with delta Body_Text =>
                                          Ada.Strings.Unbounded.To_Unbounded_String ([1 => Character'Val (16#FF#)])))
              and then not Put_Change (Changed, (Text with delta Page => Changed.Pages + 1))
              and then not Put_Change (Changed, (Gone with delta Bounds => ((0.0, 0.0), (2.0E10, 1.0)))),
              "invalid changes refused");
      declare
         To_Page : constant Annotation_Change :=
           (Page => 1, Position => 4, Retargeted => True, Target_Page => 1, others => <>);
         To_Web : Annotation_Change := (Page => 1, Position => 5, Retargeted => True, others => <>);
      begin
         To_Web.URI := Ada.Strings.Unbounded.To_Unbounded_String ("https://example.org/x");
         Assert (Put_Change (Changed, To_Page) and then Put_Change (Changed, To_Web)
                 and then not Put_Change (Changed, (To_Web with delta Target_Page => 1))
                 and then not Put_Change (Changed, (To_Web with delta URI =>
                                                      Ada.Strings.Unbounded.To_Unbounded_String ("a b")))
                 and then not Put_Change (Changed, (To_Page with delta Target_Page => 0)),
                 "new link targets kept, bad ones refused");
      end;
      Assert (Save (Store, Changed) = Ready and then Load (Store, Back) = Ready
              and then Annotation_Changes."=" (Back.Changes, Changed.Changes), "changes restored");
      Assert (Put_Change (Changed, (Gone with delta Removed => False)) and then Change_Index (Changed, 1, 2) = 0
              and then Changed.Changes (Change_Index (Changed, 1, 5)).Retargeted
              and then Natural (Changed.Changes.Length) = 3, "a change forgotten");
      declare
         Locked : Snapshot := Inspect (Original);
      begin
         Locked.Encrypted := True;
         Assert (Put_Change (Locked, Gone) and then Natural (Locked.Changes.Length) = 1, "held for protected files");
         Check_Held (Locked, "annotations");
      end;
      Assert (Delete (Store, Changed) = Ready, "forget changes");
   end Check_Annotation_Changes;

   --  Forty more changes keep only the newest Most_Undo for undoing.
   procedure Check_Bounded (Marked : in out Snapshot) is
   begin
      for I in 1 .. Most_Undo + 8 loop
         Assert (Put (Marked, Mark'(Kind => Note, others => <>)), "room for notes");
      end loop;
      for I in 1 .. Most_Undo loop
         Assert (Undo (Marked), "kept changes");
      end loop;
      Assert (not Undo (Marked) and then Marked.Entries.Last_Index = 10, "at most" & Most_Undo'Image & " changes");
   end Check_Bounded;

   --  Marks are found by their note, label or quote, ignoring case.
   procedure Check_Find is
      function UTF_8 (Value : Wide_Wide_String) return String is
        (Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Value));
      Entries : Marks.Vector;
   begin
      Entries.Append (Mark'(Kind => Note, Body_Text => To_Unbounded_String ("Grocery list"), others => <>));
      Entries.Append (Mark'(Kind => Bookmark, Label => To_Unbounded_String ("Chapter Two"), others => <>));
      Entries.Append (Mark'(Kind => Highlight, Quote => To_Unbounded_String (UTF_8 ("Über alles")), others => <>));
      Entries.Append (Mark'(Kind => Highlighter, Body_Text => To_Unbounded_String ("two lists"), others => <>));
      Assert (Listed_Count (Entries, "") = 4 and then Listed (Entries, "", 3) = 3, "an empty find lists all");
      Assert (Listed_Count (Entries, "LIST") = 2 and then Listed (Entries, "LIST", 1) = 1
              and then Listed (Entries, "LIST", 2) = 4, "in order, ignoring case");
      Assert (Listed_Count (Entries, "two") = 2 and then Listed (Entries, "two", 1) = 2, "labels are found");
      Assert (Matches (Entries (3), UTF_8 ("über")) and then not Matches (Entries (3), "uber"), "UTF-8 case folding");
      Assert (Listed_Count (Entries, "zebra") = 0 and then not Matches (Entries (1), [1 => Character'Val (16#FF#)]),
              "nothing found");
      declare
         --  Words naming a mark, as the marks list gives its kind in the interface language.
         function Named (Item : Mark) return String is (if Item.Kind = Bookmark then "Lesezeichen" else "");
      begin
         Assert (Listed_Count (Entries, "lesezeichen", Named'Access) = 1
                 and then Listed (Entries, "LESEZEICHEN", 1, Named'Access) = 2
                 and then Listed_Count (Entries, "lesezeichen") = 0, "the words naming a mark are found");
      end;
      declare
         --  A note on page 1 with a newer reply, a bookmark on page 3 newest of all, and an undated highlight on
         --  page 2.
         Kept : Marks.Vector;
         function Dated (Item : Mark; Date : String) return Mark is
           ((Item with delta Modified => Date));
         --  The indexes of all the marks, in Order.
         function Listing (Order : Mark_Order) return String is
            Shown : Ada.Strings.Unbounded.Unbounded_String;
         begin
            for P in 1 .. Listed_Count (Kept, "") loop
               Ada.Strings.Unbounded.Append (Shown, Listed (Kept, "", P, null, Order)'Image);
            end loop;
            return Ada.Strings.Unbounded.To_String (Shown);
         end Listing;
      begin
         Kept.Append (Dated ((Kind => Note, Page => 1, others => <>), "2027-01-01 10:00:00"));
         Kept.Append (Dated ((Kind => Note, Page => 1, Reply_To => [others => 'a'], others => <>),
                             "2027-01-02 10:00:00"));
         Kept.Append (Dated ((Kind => Bookmark, Page => 3, others => <>), "2027-01-05 10:00:00"));
         Kept.Append (Mark'(Kind => Highlight, Page => 2, others => <>));
         Assert (Listing (As_Kept) = " 1 2 3 4", "as kept:" & Listing (As_Kept));
         Assert (Listing (By_Page) = " 1 2 4 3", "by page, the reply under its note:" & Listing (By_Page));
         Assert (Listing (By_Date) = " 3 1 2 4", "by date, newest first, undated last:" & Listing (By_Date));
         Assert (Listing (By_Kind) = " 3 4 1 2", "by kind:" & Listing (By_Kind));
         Assert (Listed (Kept, "", 1, Order => By_Date) = 3 and then Listed_Count (Kept, "") = 4,
                 "the order changes only the places");
      end;
   end Check_Find;

   --  A removal and a reset are undone like any change.
   procedure Check_Removal_Undone (Marked : in out Snapshot) is
   begin
      Remove (Marked, 1);
      Clear_Marks (Marked);
      Assert (Marked.Entries.Is_Empty and then Undo (Marked) and then Marked.Entries.Last_Index = 1
              and then Undo (Marked) and then Marked.Entries.Last_Index = 2, "removal and reset undone");
   end Check_Removal_Undone;

   --  Changes to the marks undo and redo in order, a new change ends redoing, and the history is never saved.
   procedure Check_History is
      Marked : Snapshot := Inspect (Original);
      Back : Snapshot := Marked;
      function Note (Text : String) return Mark is
        (Kind => Note, Body_Text => To_Unbounded_String (Text), others => <>);
   begin
      Assert (not Undo (Marked) and then not Redo (Marked), "nothing to undo");
      Assert (Put (Marked, Note ("a")) and then Put (Marked, Note ("b")), "two notes");
      Assert (Undo (Marked) and then Marked.Entries.Last_Index = 1 and then Undo (Marked)
              and then Marked.Entries.Is_Empty and then not Undo (Marked), "undo in order");
      Assert (Redo (Marked) and then Marked.Entries (1).Body_Text = "a" and then Put (Marked, Note ("c"))
              and then not Redo (Marked), "a new change ends redoing");
      Check_Removal_Undone (Marked);
      Check_Bounded (Marked);
      Assert (Save (Store, Marked) = Ready and then Load (Store, Back) = Ready and then not Undo (Back)
              and then Back.Entries.Last_Index = 10, "the history stays in memory");
      Forget_History (Marked);
      Assert (not Redo (Marked), "history forgotten");
      Assert (Delete (Store, Marked) = Ready, "forget history marks");
   end Check_History;

   --  The settings panel's fields show the preferences, and a change outside a field's values is refused.
   procedure Check_Settings_Form is separate;
   procedure Check_Recovery is
   begin
      declare
         Path : constant String := Dir & "/" & Value.Digest & ".json";
      begin
         Assert (Export (Store, Value, Original, Path, False, True, True) = Refused, "private destination");
         declare
            Broken : Snapshot := Value;
         begin
            Broken.Entries (1).Created := "2026-02-31 00:00:00";
            Assert (Save (Store, Broken) = Refused, "invalid calendar date");
         end;
         Assert (F.Write (Path, "{", True) and then Load (Store, Value) = Recovered
                 and then Value.Entries (1).Color = 0, "recover last good");
         Assert (F.Write (Path, "{""schema"":2}", True) and then Load (Store, Value) = Incompatible
                 and then Save (Store, Value) = Incompatible, "future schema");
         Assert (Delete (Store, Value) = Ready and then not D.Exists (Path) and then not D.Exists (Path & ".bak"),
                 "delete state only");
         Assert (Save (Store, Value) = Conflict, "missing base");
         Value := Inspect (Original);
         Assert (F.Write (Path, "{}") and then Load (Store, Value) = Damaged, "incomplete schema");
         Assert (F.Write (Path & ".bak", "[]") and then Load (Store, Value) = Damaged, "invalid backup");
         Assert (Delete (Store, Value) = Ready, "discard corrupt data");
         Check_Drawings;
         Check_History;
         Check_Find;
         Check_Shapes;
         Check_Pictures;
         Check_Replies;
         Check_Signature_Art;
         Check_Annotation_Changes;
         Check_Crops;
         Check_Field_Values;
         Value.Encrypted := True;
         Assert (Put (Value, M) and then Save (Store, Value) = Ready and then Index (F.Read (Path), "Reader") = 0,
                 "no automatic protected quotes");
         Assert (Export (Store, Value, Original, Output, False, True, False) = Refused, "restricted export");
         Assert (not F.Write ("", "data"), "empty destination");
         Assert (not F.Write (Temp & "/missing/file", "data"), "storage failure");
      end;
   end Check_Recovery;

begin

   Check_Round_Trip;

   Check_Invalid_Marks;
   M.Color := 2;
   Assert (Put (Value, M, 1) and then Value.Entries (1).Id = Old.Entries (1).Id, "edit");
   Acknowledge (Value, 1);
   Assert (Value.Saved < Value.Revision and then Save (Store, Value) = Ready, "stale acknowledgement");
   Acknowledge (Value, 2);
   Remove (Old, 1);
   Assert (Save (Store, Old) = Conflict, "stale writer");
   Again.Repair := not Again.Repair;
   Assert (Load (Store, Again) = Incompatible, "different repair policy");
   Again := Inspect (Root & "tests/fixtures/mixed.pdf");
   Assert (Load (Store, Again) = Missing and then Again.Entries.Is_Empty, "changed bytes");
   Check_Exports;
   Check_Markups;
   Check_PDF_Copy;
   Check_Protected_Copies;
   Check_Printing;
   Check_Print_Layout;
   Check_Compare;
   Check_Folder_Search;
   Check_Batch;
   Check_Media;
   Check_Page_Files;
   Check_Repaired_Copies;
   Check_Encrypted_Writes;
   Check_Stamps_And_Comments;
   Check_Document_Exports;
   Check_Pages_In_Place;
   Check_Page_Moves;
   Check_Blanks_And_Split;
   Check_Key_Files;
   Check_Attachment_Files;
   Check_Trusted;

   Check_Recovery;
   Check_Settings_Form;
   Config.Recent.Append (D.Full_Name (Original));
   Assert (not Settings.Save (Store, Config), "duplicate recent paths");
   Config.Recent.Clear;
   Assert (Settings.Save (Store, Config)
           and then Index (F.Read (Dir & "/settings.toml.bak"), Original) = 0, "forget recent backup");
   Assert (F.Write (Dir & "/settings.toml", "schema = 2", True)
           and then not Settings.Load (Store, Loaded) and then not Loaded.Writable
           and then not Settings.Save (Store, Loaded), "future preferences");
   S.Shutdown (App);
   --  Windows removes no file that is open, the writer lock included.
   F.Release (Store);
   F.Release (Second);
   D.Delete_Tree (Temp);
exception
   when others =>  --  AQ: audited exception boundary. Stop the session and remove its profile before propagating.
      S.Shutdown (App);
      F.Release (Store);
      F.Release (Second);
      if D.Exists (Temp) then
         D.Delete_Tree (Temp);
      end if;
      raise;
end State_Checks;
