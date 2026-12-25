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
         Viewer_Signatures.Read (Doc, Cancel'Unchecked_Access, Found, Partial);
         Assert (not Partial and then Natural (Found.Length) = 1, "one signature");
         Assert (Found (1).Result = Viewer_Signatures.Unverified_Signer and then not Found (1).Weak
                 and then not Found (1).Changed_Later, "unchanged, signer not verified " & Found (1).Result'Image);
         Assert (Found (1).Signer = "Pdflib Test Signer" and then Found (1).Reason = "Test"
                 and then Found (1).Field = "Approval" and then Index (Found (1).Time, "2027-") = 1, "signer details");
         Doc.Close;
         Data (Data'First + 10) := Data (Data'First + 10) xor 1;
         Doc.Open_Memory (Data, Limits.Default_Profile, Result);
         Viewer_Signatures.Read (Doc, Cancel'Unchecked_Access, Found, Partial);
         Assert (Result = Success and then Natural (Found.Length) = 1
                 and then Found (1).Result = Viewer_Signatures.Invalid,
                 "changed after signing");
         Doc.Close;
      end;
      Doc.Open_Memory (Fixture_PDFs.Basic, Limits.Default_Profile, Result);
      Viewer_Signatures.Read (Doc, Cancel'Unchecked_Access, Found, Partial);
      Assert (Found.Is_Empty and then not Partial, "unsigned");
      Doc.Close;
   end Check_Signatures;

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
