with Viewer_Compactions;
with Viewer_Redactions;
with Pdflib.Page_Copies.Redactions;
separate (State_Checks)
--  A document that opens only with repair: its cross-reference offset points at the wrong byte. A page image
--  and an unchanged copy of it are made with repair, as its tab was opened, where a strict open is refused.
--  Redacted, smaller and rearranged copies are refused for any repaired document, as pdflib refuses them.
procedure Check_Repaired_Copies is
   Broken : constant String := Temp & "/needs-repair.pdf";
   Fonts : constant String := Root & "share/fonts/urw-base35";
   Data : constant String := To_String (F.Read (Original));
   Mark : constant Natural := Ada.Strings.Fixed.Index (Data, "startxref", Going => Ada.Strings.Backward);
   Areas : Pdflib.Page_Copies.Redactions.Area_Vectors.Vector;
   Pages : Pdflib.Page_Copies.Choice_Vectors.Vector;
   Repaired : Snapshot;
   Doc : Pdflib.Documents.Document;
begin
   Assert (Mark > 0 and then F.Write (Broken, Data (Data'First .. Mark - 1) & "startxref" & ASCII.LF & "1"
                                      & ASCII.LF & "%%EOF" & ASCII.LF), "broken copy written");
   Pdflib.Documents.Open_File (Doc, Broken, Pdflib.Limits.Default_Profile, Code, Repair => False);
   Assert (Code /= Pdflib.Success, "strict open refused");
   Repaired := Inspect (Broken);
   Assert (Repaired.Repair, "opened with repair");
   Areas.Append (Pdflib.Page_Copies.Redactions.Area'(Page => 1, Box => ((10.0, 10.0), (60.0, 60.0))));
   Pages.Append (Pdflib.Page_Copies.Page_Choice'(Page => 1, others => <>));
   Assert (Viewer_Redactions.Save (Store, Repaired, Broken, Temp & "/repaired-redacted.pdf", Fonts, Areas, False)
           = Refused, "redacted copy of a repaired document");
   Assert (Viewer_Compactions.Save (Store, Repaired, Broken, Temp & "/repaired-smaller.pdf", Fonts, True, False)
           = Refused, "smaller copy of a repaired document");
   Assert (Viewer_Page_Copies.Save (Store, Repaired, Broken, "", Temp & "/repaired-pages.pdf", Pages, False)
           = Refused, "pages of a repaired document");
   Assert (Viewer_Page_Files.Save_Page (Store, Repaired, Broken, Temp & "/repaired-page.png", 1, False, True)
           = Ready, "page image of a repaired document");
   Assert (Viewer_Page_Files.Save_As (Store, Repaired, Broken, Temp & "/repaired-copy.pdf", False) = Ready,
           "unchanged copy of a repaired document");
end Check_Repaired_Copies;
