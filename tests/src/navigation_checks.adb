with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with AUnit.Assertions; use AUnit.Assertions;
with Fixture_PDFs;
with Pdflib; use Pdflib;
with Pdflib.Documents;
with Pdflib.Limits;
with Pdflib.Navigation;
with Pdflib.Cancellation;
with Viewer_Details; use Viewer_Details;
with Viewer_Signatures;
with Viewer_Attachments;
with Viewer_Trust;
with Attachment_Fixture;
with Fake_Revocation;
with Pdflib.Testing.Signing;
with Pdflib.Testing.Writer;
with Interfaces;
procedure Navigation_Checks is
   use type Navigation.Target_Kind;
   Doc : Documents.Document;
   Result : Status;
   Cancel : aliased Cancellation.Token;
   A, B : Panel;
   procedure Check_Links is
   begin
      Assert (Web ("https://example.org/a?b=c") and then Web ("http://example.org")
              and then Web ("https://example.org/a%20b.pdf") and then not Web ("https://example.org/%2")
              and then not Web ("javascript:alert(1)") and then not Web ("file:///etc/passwd")
              and then not Web ("https://example.org@bad.org") and then not Web ("https://bad.org/" & ASCII.LF)
              and then not Web ("https://bad.org/%00") and then not Web ("https://a..b"), "URL policy");
   end Check_Links;

   --  A signed document checks as unchanged with an unverified signer; one changed byte makes it invalid.
   procedure Check_Signatures is
      use type Interfaces.Unsigned_8;
      use type Viewer_Signatures.Verdict;
      W : Pdflib.Testing.Writer.Writer;
      Found : Viewer_Signatures.Lists.Vector;
      Partial : Boolean;
   begin
      Pdflib.Testing.Signing.Base (W);
      Pdflib.Testing.Signing.Sign (W, 5, 10);
      declare
         Data : Byte_Array := Pdflib.Testing.Writer.Bytes (W);
      begin
         Doc.Open_Memory (Data, Limits.Default_Profile, Result);
         Assert (Result = Success, "signed open");
         Viewer_Signatures.Read (Doc, Cancel'Unchecked_Access, Viewer_Signatures.Anchor_Lists.Empty_Vector, Found,
                                 Partial);
         Assert (not Partial and then Natural (Found.Length) = 1, "one signature");
         Assert (Found (1).Result = Viewer_Signatures.Unverified_Signer and then not Found (1).Weak
                 and then not Found (1).Changed_Later, "unchanged, signer not verified " & Found (1).Result'Image);
         Assert (Found (1).Signer = "Pdflib Test Signer" and then Found (1).Reason = "Test"
                 and then Found (1).Field = "Approval" and then Index (Found (1).Time, "2027-") = 1, "signer details");
         Doc.Close;
         Data (Data'First + 10) := Data (Data'First + 10) xor 1;
         Doc.Open_Memory (Data, Limits.Default_Profile, Result);
         Viewer_Signatures.Read (Doc, Cancel'Unchecked_Access, Viewer_Signatures.Anchor_Lists.Empty_Vector, Found,
                                 Partial);
         Assert (Result = Success and then Natural (Found.Length) = 1
                 and then Found (1).Result = Viewer_Signatures.Invalid,
                 "changed after signing");
         Doc.Close;
      end;
      Doc.Open_Memory (Fixture_PDFs.Basic, Limits.Default_Profile, Result);
      Viewer_Signatures.Read (Doc, Cancel'Unchecked_Access, Viewer_Signatures.Anchor_Lists.Empty_Vector, Found,
                                 Partial);
      Assert (Found.Is_Empty and then not Partial, "unsigned");
      Doc.Close;
   end Check_Signatures;

   --  A trusted root makes the signature valid; an unrelated one leaves the signer unverified.
   procedure Check_Trust is
      use type Viewer_Signatures.Verdict;
      use Pdflib.Testing.Signing;
      W : Pdflib.Testing.Writer.Writer;
      Found : Viewer_Signatures.Lists.Vector;
      Anchors : Viewer_Signatures.Anchor_Lists.Vector;
      Partial : Boolean;
      function Verdict_With (Name : Certificate_Name) return Viewer_Signatures.Verdict is
      begin
         Anchors.Clear;
         Anchors.Append (Certificate (Name));
         Viewer_Signatures.Read (Doc, Cancel'Unchecked_Access, Anchors, Found, Partial);
         return Found (1).Result;
      end Verdict_With;
      function Text (Data : Byte_Array) return String is ([for B of Data => Character'Val (B)]);
      function PEM (Data : Byte_Array) return String is
         Alphabet : constant String := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
         Encoded, Lines : Unbounded_String;
         I : Natural := Data'First;
         First : Positive := 1;
      begin
         while I <= Data'Last loop
            declare
               Left : constant Natural := Data'Last - I + 1;
               N : constant Natural := Natural (Data (I)) * 65_536
                 + (if Left > 1 then Natural (Data (I + 1)) * 256 else 0)
                 + (if Left > 2 then Natural (Data (I + 2)) else 0);
            begin
               Append (Encoded, Alphabet (N / 262_144 + 1) & Alphabet (N / 4096 mod 64 + 1)
                       & (if Left > 1 then Alphabet (N / 64 mod 64 + 1) else '=')
                       & (if Left > 2 then Alphabet (N mod 64 + 1) else '='));
               I := I + 3;
            end;
         end loop;
         while First <= Length (Encoded) loop
            Append (Lines, Slice (Encoded, First, Natural'Min (Length (Encoded), First + 63)) & ASCII.LF);
            First := First + 64;
         end loop;
         return "-----BEGIN CERTIFICATE-----" & ASCII.LF & To_String (Lines) & "-----END CERTIFICATE-----" & ASCII.LF;
      end PEM;
   begin
      Base (W);
      Sign (W, 5, 10);
      Doc.Open_Memory (Pdflib.Testing.Writer.Bytes (W), Limits.Default_Profile, Result);
      Assert (Verdict_With (Root) = Viewer_Signatures.Valid, "trusted root: " & Found (1).Result'Image);
      Assert (Verdict_With (Other_Root) = Viewer_Signatures.Unverified_Signer,
              "unrelated root: " & Found (1).Result'Image);
      --  Online: the trusted signer's two sources are fetched once each, and the CRL settles revocation.
      Anchors.Clear;
      Anchors.Append (Certificate (Root));
      Viewer_Signatures.Read (Doc, Cancel'Unchecked_Access, Anchors, Found, Partial);
      Assert (Found (1).Unrevoked_Unknown and then not Found (1).Checked_Online, "offline, revocation unknown");
      Viewer_Signatures.Read (Doc, Cancel'Unchecked_Access, Anchors, Found, Partial,
                              Fetch => Fake_Revocation.Fetch'Access);
      Assert (Fake_Revocation.Calls = 2 and then Fake_Revocation.OCSP_Calls = 1,
              "fetched each source once:" & Fake_Revocation.Calls'Image);
      Assert (Found (1).Result = Viewer_Signatures.Valid and then not Found (1).Unrevoked_Unknown
              and then Found (1).Checked_Online, "checked online: " & Found (1).Result'Image);
      --  An untrusted signer has nothing to fetch.
      Fake_Revocation.Calls := 0;
      Anchors.Clear;
      Anchors.Append (Certificate (Other_Root));
      Viewer_Signatures.Read (Doc, Cancel'Unchecked_Access, Anchors, Found, Partial,
                              Fetch => Fake_Revocation.Fetch'Access);
      Assert (Fake_Revocation.Calls = 0 and then not Found (1).Checked_Online, "untrusted, not fetched");
      --  The computer's authorities do not include the test root.
      Viewer_Signatures.Read (Doc, Cancel'Unchecked_Access, Viewer_Signatures.Anchor_Lists.Empty_Vector, Found,
                              Partial, System_Trust => True);
      Assert (Found (1).Result = Viewer_Signatures.Unverified_Signer, "system trust: " & Found (1).Result'Image);
      Doc.Close;
      Assert (Viewer_Trust.Decode (Text (Certificate (Root)), Anchors) and then Natural (Anchors.Length) = 1
              and then Anchors (1) = Certificate (Root), "DER");
      Assert (Viewer_Trust.Decode ("comment" & ASCII.LF & PEM (Certificate (Root)) & PEM (Certificate (Signer)),
                                   Anchors)
              and then Natural (Anchors.Length) = 2 and then Anchors (2) = Certificate (Signer), "PEM bundle");
      Assert (not Viewer_Trust.Decode ("not a certificate", Anchors) and then not Viewer_Trust.Decode ("", Anchors)
              and then not Viewer_Trust.Decode ("-----BEGIN CERTIFICATE-----" & ASCII.LF & "AAAA" & ASCII.LF
                                                & "-----END CERTIFICATE-----" & ASCII.LF, Anchors),
              "not certificates");
   end Check_Trust;

   --  Attachments are listed with their details; names are made safe to save under.
   procedure Check_Attachments is
      Found : Viewer_Attachments.Lists.Vector;
      Partial : Boolean;
   begin
      Doc.Open_Memory (Attachment_Fixture.Bytes, Limits.Default_Profile, Result);
      Viewer_Attachments.Read (Doc, Cancel'Unchecked_Access, Found, Partial);
      Assert (not Partial and then Natural (Found.Length) = 3, "three attachments");
      Assert (Found (1).Name = "../notes:1.txt" and then Found (1).Description = "Meeting notes"
              and then Found (1).Embedded and then Found (1).Size_Known and then Found (1).Size = 5
              and then Found (1).Index = 1, "embedded file");
      Assert (Found (2).Name = "elsewhere.pdf" and then not Found (2).Embedded, "external file");
      Assert (Found (3).Name = "pin.bin" and then Found (3).Page = 1 and then Found (3).Embedded, "page file");
      Doc.Close;
      Assert (Viewer_Attachments.File_Name ("../notes:1.txt") = "notes_1.txt"
              and then Viewer_Attachments.File_Name ("C:\dir\a?b.pdf") = "a_b.pdf"
              and then Viewer_Attachments.File_Name ("..") = "attachment"
              and then Viewer_Attachments.File_Name ("dir/") = "attachment"
              and then Viewer_Attachments.File_Name ("a" & ASCII.LF & "b") = "a_b"
              and then Viewer_Attachments.File_Name ([1 .. 300 => 'x'])'Length = 120, "file names");
   end Check_Attachments;

   procedure Check_Basic is
   begin
      Doc.Open_Memory (Fixture_PDFs.Basic, Limits.Default_Profile, Result);
      Assert (Result = Success, "basic open");
      Read (Doc, 1, Cancel'Unchecked_Access, A);
      Assert (A.Entries.First_Element.Caption = "Start" and then A.Entries (1).Target.Destination.Valid
              and then A.Entries (2).Category = Link and then A.Entries (2).Target.Destination.Page = 1, "direct");
      Assert ((for some R of A.Entries => R.Category = Field and then Index (R.Caption, "Ada") > 0), "field");
      Assert ((for some R of A.Entries => R.Category = Widget and then R.Field_Name = "Name" and then R.State = "Ada"
               and then abs (R.Bounds.Lower_Left.X - 10.0) < 0.01 and then abs (R.Bounds.Upper_Right.Y - 50.0) < 0.01),
              "fillable widget");
      Doc.Close;
   end Check_Basic;

begin

   Check_Links;
   Check_Basic;
   Check_Signatures;
   Check_Trust;
   Check_Attachments;
   Doc.Open_Memory (Fixture_PDFs.Navigation_Sample, Limits.Default_Profile, Result);
   Assert (Result = Success, "navigation open");
   Read (Doc, 1, Cancel'Unchecked_Access, A);
   Read (Doc, 2, Cancel'Unchecked_Access, B);
   Assert (A.Label = "same" and then A.Label = B.Label and then A.Page /= B.Page, "duplicate labels");
   Assert (A.Inert_Activity and then A.Entries (1).Caption = "Parent" and then A.Entries (2).Level = 2
           and then A.Entries (2).Target.Destination.Page = 2, "nested named destination");
   Assert (A.Entries (3).Target.Kind = Navigation.No_Target
           and then A.Entries (4).Target.Kind = Navigation.External_URI, "blocked and confirmable links");
   Assert ((for some R of A.Entries => R.Category = Field and then R.Withheld)
           and then (for all R of A.Entries => Index (R.Caption, "secret") = 0), "withheld");
   Assert ((for all R of A.Entries => R.Category /= Widget)
           and then (for all R of A.Entries => Index (R.State, "secret") = 0), "password fields are not filled in");
   Doc.Close;
end Navigation_Checks;
