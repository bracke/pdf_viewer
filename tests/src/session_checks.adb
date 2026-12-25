with Ada.Strings.Wide_Wide_Unbounded;
with Ada.Strings.Unbounded;
with Viewer_Text;
with GNAT.OS_Lib;
with Pdflib.Testing.Encryptor;
with Pdflib.Testing.Writer;
with Fixture_PDFs;
with Ada.Directories;
with Ada.Real_Time; use Ada.Real_Time;
with AUnit.Assertions; use AUnit.Assertions;
with Viewer_Sessions; use Viewer_Sessions;
with Pdflib; use Pdflib;
with Pdflib.Diagnostics;

procedure Session_Checks is
   Root : constant String := (if Ada.Directories.Exists ("share/fonts") then "" else "../");
   Fixtures : constant String := Root & "../pdflib/tests/fixtures/";
   Plain : constant String := Fixtures & "encryption/office-calc-plain.pdf";
   Broken : constant String := Fixtures & "structure/damaged_encrypted.pdf";
   App : Controller;
   First, Second, Other : Session_Id;
   Input : Secret;
   OK : Boolean;
   Result : Status;
   Received : Natural := 0;
   procedure Receive (Version : Stamp; Page, Width, Height : Positive; Data : Byte_Array) is
   begin
      Assert (Version = Inspect (App, First).Version and then Page = 1, "current result");
      Assert (Data'Length = Width * Height * 4 and then Width <= 128 and then Height <= 128, "bounded preview");
      Received := Received + 1;
   end Receive;
   package VT renames Viewer_Text;
   package Wide renames Ada.Strings.Wide_Wide_Unbounded;
   Returned : Natural := 0;
   Reply : VT.Reply;
   procedure Capture (Version : Stamp; Value : VT.Reply) is
   begin
      Assert (Inspect (App, Version.Id).Version.Document = Version.Document, "current text");
      Returned := Returned + 1;
      Reply := Value;
   end Capture;
   procedure Drain is
      Deadline : constant Time := Clock + Seconds (30);
   begin
      while Pending (App) > 0 loop
         Poll (App, Receive'Access, Text_Ready => Capture'Access);
         Assert (Clock < Deadline, "bounded completion");
         delay 0.001;
      end loop;
   end Drain;
   procedure Check_Encrypted (Name : String; Revision : Positive) is
      Id : Session_Id;
      procedure Try (Password : String) is
      begin
         Set (Input, Password, OK);
         Assert (OK and then Mask (Input) = String'(1 .. Password'Length => '*'), "password masked");
         Answer (App, Id, Input, Result);
         Assert (Result = Success and then Length (Input) = 0, "input consumed");
         Drain;
      end Try;
   begin
      Open (App, (if Revision = 5 then Name else Fixtures & "encryption/office-calc-" & Name & ".pdf"), Id, Result);
      Drain;
      Assert (Inspect (App, Id).Password = Required and then not Allowed (App, Id, Copy_Text), "initial challenge");
      Try ("wrong");
      Assert (Inspect (App, Id).Password = Incorrect, "incorrect challenge");
      Try ("user");
      declare
         Info : constant Snapshot := Inspect (App, Id);
      begin
         Assert (Info.Result = Success and then Info.Security.Revision = Revision, "revision" & Revision'Image);
         Assert (not Allowed (App, Id, Copy_Text) and then not Allowed (App, Id, Export_Text)
                 and then not Allowed (App, Id, Expose_Selection) and then Allowed (App, Id, Search_Page),
                 "restricted");
         Assert (Allowed (App, Id, Accessible_Text) = Info.Security.Allowed.Extract_For_Accessibility,
                 "separate accessibility permission");
         Returned := 0;
         Request_Text (App, Id, (Kind => VT.Select_Range, Last => (Position => 0, others => <>),
                       others => <>), Result);
         Drain;
         Assert (Returned = 1 and then Ada.Strings.Unbounded.Length (Reply.Content) = 0, "selection policy");
         Request_Text (App, Id, (Kind => VT.Read_Aloud, others => <>), Result);
         Assert ((Result = Success) = Allowed (App, Id, Accessible_Text), "accessible extraction admission");
         Drain;
      end;
      Reload (App, Id, True, Result);
      Drain;
      Cancel_Open (App, Id);
      Assert (Inspect (App, Id).Password = None and then Inspect (App, Id).Pages > 0, "preserve after cancel");
      Reload (App, Id, True, Result);
      Drain;
      Try ("owner");
      Assert (Allowed (App, Id, Copy_Text) and then not Allowed (App, Id, Save_Quote)
              and then Inspect (App, Id).Version.Document = 2, "owner and persistence");
      Close (App, Id);
   end Check_Encrypted;
   procedure Synthetic is
      package OS renames GNAT.OS_Lib;
      package Enc renames Pdflib.Testing.Encryptor;
      use type OS.File_Descriptor;
      Name : OS.String_Access;
      FD : OS.File_Descriptor := OS.Invalid_FD;
      Created : Boolean := False;
      Id : Session_Id := 0;
      Key : constant String := "0123456789abcdef";
      E : constant Enc.Encryption := Enc.Make
        ((Version => 5, Revision => 5, Key_Bytes => 32, Strings => Enc.AESV3, Streams => Enc.AESV3,
          P => -3904, others => <>), "user", "owner", Key);
      function Sample (Handler : String) return String is
         W : Pdflib.Testing.Writer.Writer;
      begin
         W.Header;
         W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
         W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
         W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 100 100] >>");
         W.Object (4, Handler);
         W.Classic_Xref ("<< /Size 5 /Root 1 0 R /Encrypt 4 0 R /ID [" & Enc.Hex (Key) & Enc.Hex (Key) & "] >>");
         return W.Text;
      end Sample;
      procedure Write (Data : String) is
      begin
         OS.Create_Temp_File (FD, Name);
         Created := FD /= OS.Invalid_FD;
         Assert (Created and then OS.Write (FD, Data'Address, Data'Length) = Data'Length, "scratch file");
      end Write;
      procedure Cleanup is
      begin
         Close (App, Id);
         if Created then
            Created := False;
            OS.Close (FD);
            Ada.Directories.Delete_File (Name.all);
            OS.Free (Name);
         end if;
      end Cleanup;
   begin
      Write (Sample (Enc.Dictionary (E)));
      Check_Encrypted (Name.all, 5);
      Cleanup;
      Write (Sample ("<< /Filter /Unrecognized /V 5 >>"));
      Open (App, Name.all, Id, Result);
      Drain;
      Assert (Inspect (App, Id).Result = Encrypted_Document and then Inspect (App, Id).Password = None,
              "unknown handler " & Inspect (App, Id).Result'Image);
      Cleanup;
      Write ("");
      Open (App, Name.all, Id, Result);
      Drain;
      Assert (Inspect (App, Id).Pages = 0 and then Inspect (App, Id).Result /= Success, "empty file");
      Cleanup;
      declare
         W : Pdflib.Testing.Writer.Writer;
         Missed : Natural := 0;
         Code : Status;
         procedure Missing (Version : Stamp; Page : Positive; Panel : Boolean) is
         begin
            Assert (Version.Id = Id and then Page = 2 and then not Panel, "sidebar failure reported");
            Missed := Missed + 1;
         end Missing;
         Deadline : constant Time := Clock + Seconds (30);
      begin
         W.Header;
         W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
         W.Object (2, "<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>");
         W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 100 100] >>");
         W.Object (4, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 100 100] /Contents 5 0 R >>");
         W.Object (5, "<< /Length 4 /Filter /Unrecognized >>" & ASCII.LF & "stream" & ASCII.LF & "q Q" & ASCII.LF
                   & "endstream");
         W.Classic_Xref ("<< /Size 6 /Root 1 0 R >>");
         Write (W.Text);
         Open (App, Name.all, Id, Result);
         Drain;
         Assert (Inspect (App, Id).Result = Success and then Inspect (App, Id).Pages = 2, "two-page sample");
         Preview (App, Id, 2, 32, Code);
         Assert (Code = Success, "sidebar preview admitted");
         while Pending (App) > 0 loop
            Poll (App, Unavailable => Missing'Access);
            Assert (Clock < Deadline, "bounded preview");
            delay 0.001;
         end loop;
         Assert (Missed = 1, "broken page preview fails");
         Assert (Inspect (App, Id).Result = Success, "tab result kept " & Inspect (App, Id).Result'Image);
         Cleanup;
      end;
      Write ("broken beyond repair");
      Open (App, Name.all, Id, Result);
      Drain;
      Assert (Inspect (App, Id).Result = Invalid_Document, "irreparable");
      Cleanup;
      declare
         Data : constant Byte_Array := Fixture_PDFs.Basic;
         Raw : constant String := [for B of Data => Character'Val (B)];
         Byte : constant String := "Z";
      begin
         Write (Raw);
         Open (App, Name.all, Id, Result);
         Drain;
         Assert (Allowed (App, Id, Copy_Text), "opened scratch");
         delay 0.02;
         OS.Lseek (FD, 15, OS.Seek_Set);
         Assert (OS.Write (FD, Byte'Address, 1) = 1, "mutation");
         Poll (App);
         Drain;
         Assert (Inspect (App, Id).Changed and then not Allowed (App, Id, Save_Position)
                 and then Inspect (App, Id).Digest = Fingerprint'(others => ' '), "invalidate session");
         Cleanup;
      end;
   exception
      when others =>  --  AQ: audited exception boundary. Release the synthetic session and propagate.
         Cleanup;
         raise;
   end Synthetic;
   procedure Check_Opening is
   begin
      Set (Input, [1 .. 128 => 'x'], OK);
      Assert (not OK and then Length (Input) = 0, "password bound");
      Set (Input, Character'Val (192) & Character'Val (128), OK);
      Assert (not OK, "invalid UTF-8");
      Start (App, Root & "share/fonts/urw-base35", Result);
      Assert (Result = Success, "start");
      Open (App, "", Other, Result);
      Assert (Result = Invalid_Argument and then Other = 0, "empty path");
      Open (App, Fixtures & "absent.pdf", Other, Result);
      Drain;
      Assert (Inspect (App, Other).Result = IO_Error, "missing");
      Close (App, Other);
      Open (App, "/dev/null", Other, Result);
      Drain;
      Assert (Inspect (App, Other).Result = IO_Error, "special");
      Close (App, Other);
      Open (App, Root & "tests/fixtures/basic.pdf", First, Result);
      Drain;
      Returned := 0;
      for I in 1 .. 6 loop
         Request_Text (App, First, (Query => Wide.To_Unbounded_Wide_Wide_String
                       (if I = 6 then "reader" else "obsolete"), others => <>), Result);
      end loop;
      Move_View (App, First);
      Drain;
      Assert (Returned = 1 and then Reply.Results.Last_Index = 1, "only latest query across viewport changes");
      Request_Text (App, First, (Query => Wide.To_Unbounded_Wide_Wide_String ("reader"), others => <>), Result);
      Cancel_Text (App, First, VT.Find);
      Drain;
      Assert (Returned = 1, "explicit cancellation");
      Close (App, First);
   end Check_Opening;

   procedure Check_Reload is
   begin
      Open (App, Plain, First, Result);
      Open (App, Broken, Second, Result);
      Assert (First /= Second and then Pending (App) = 2, "independent candidates");
      Drain;
      Assert (Inspect (App, First).Result = Success and then Allowed (App, First, Copy_Text),
              "plain " & Inspect (App, First).Result'Image);
      Assert (Inspect (App, Second).Repaired and then Inspect (App, Second).Repairs (Diagnostics.Xref_Reconstructed),
              "empty password repair");
      Open (App, Plain, Other, Result);
      Assert (Other = First and then Pending (App) = 0, "activate existing tab");
      Open (App, Fixtures & "encryption/./office-calc-plain.pdf", Other, Result);
      Drain;
      Assert (Selected (App) = First and then Inspect (App, Other).Version.Id = 0, "resolved tab alias");
      Reload (App, Second, False, Result);
      Drain;
      Assert (Inspect (App, Second).Result /= Success and then Inspect (App, Second).Version.Document = 1
              and then Allowed (App, Second, Read_Page), "failed strict reopen");
   end Check_Reload;

   procedure Check_Budgets is
   begin
      Preview (App, First, 1, 128, Result);
      Drain;
      Assert (Received = 1, "preview delivered " & Inspect (App, First).Result'Image);
      Request_Tile (App, First, (others => <>), Result);
      Drain;
      Assert (Result = Success and then Resources (App).Resident_Tiles > 0, "tile cached");
      Preview (App, First, 1, 2048, Result);
      Assert (Result = Success, "reserve full preview budget");
      Preview (App, First, 1, 32, Result);
      Assert (Result = Resource_Limit_Exceeded, "memory denied");
      Request_Tile (App, First, (others => <>), Result);
      Assert (Result = Resource_Limit_Exceeded, "cached tile delivery counted against the budget");
      Request_Tile (App, First, (Factor => 2.0, others => <>), Result);
      Assert (Result = Resource_Limit_Exceeded, "new tile counted against the budget");
      declare
         Deadline : constant Time := Clock + Seconds (10);
      begin
         while Resources (App).Drawing = 0 and then Clock < Deadline loop
            delay 0.0001;
         end loop;
         Assert (Resources (App).Drawing > 0, "render under way");
         Move_View (App, First);
      end;
      Drain;
      Assert (Received = 1, "reject stale pixels");
      for K in 1 .. 84 loop
         Preview (App, First, 1, 32 + K, Result, Background => True);
         exit when Result = Resource_Limit_Exceeded;
      end loop;
      Assert (Result = Resource_Limit_Exceeded and then Pending (App) in 64 .. 83, "queue bound");
      delay 0.05;
      Assert (Resources (App).Peak in 2 .. 3 and then Resources (App).Admitted <= 3, "bounded parallel work");
      Close (App, First);
      Close (App, Second);
      Drain;
      Assert (Resources (App).Library_Bytes = 0 and then Resources (App).Preview_Bytes = 0, "release on close");
   end Check_Budgets;

begin

   Check_Opening;

   Check_Reload;
   Check_Encrypted ("rc4-40", 2);
   Check_Encrypted ("rc4-128", 3);
   Check_Encrypted ("aes-128", 4);
   Check_Encrypted ("aes-256", 6);
   Synthetic;
   Check_Budgets;
   Open (App, Plain, Other, Result);
   Assert (Other /= First and then Other /= 0, "identity not reused");
   Shutdown (App);
   Assert (Pending (App) = 0, "all workers joined");
   Start (App, Root & "share/fonts/urw-base35", Result);
   for K in 1 .. 32 loop
      Open (App, Fixtures & "missing" & K'Image, Other, Result);
      Assert (Result = Success, "tab admitted");
   end loop;
   Open (App, Plain, Other, Result);
   Assert (Result = Resource_Limit_Exceeded, "tab bound");
   Shutdown (App);
end Session_Checks;
