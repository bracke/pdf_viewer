with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with AUnit.Assertions; use AUnit.Assertions;
with Fixture_PDFs;
with Pdflib; use Pdflib;
with Pdflib.Documents;
with Pdflib.Limits;
with Pdflib.Navigation;
with Pdflib.Cancellation;
with Viewer_Details; use Viewer_Details;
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
