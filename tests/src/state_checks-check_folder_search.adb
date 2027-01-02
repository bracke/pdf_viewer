with Pdflib.Testing.Writer;
with Viewer_Folder_Search;
separate (State_Checks)
--  Searching a folder: the PDFs of the folder and of the folders inside it searched in path order, case and line
--  breaks ignored, a hidden folder, other files and a damaged PDF passed over, the bound on hits from one file, an
--  empty text and a missing folder refused.
procedure Check_Folder_Search is
   package S renames Viewer_Folder_Search;
   use type S.Outcome;
   Folder : constant String := Temp & "/folder-search";
   type String_Array is array (Positive range <>) of Unbounded_String;

   --  A PDF with one page for each text.
   function Document (Pages : String_Array) return String is
      W : Pdflib.Testing.Writer.Writer;
      Kids : Unbounded_String;
   begin
      W.Header;
      for I in Pages'Range loop
         Append (Kids, Natural'Image (10 + 2 * I) & " 0 R");
      end loop;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [" & To_String (Kids) & " ] /Count" & Natural'Image (Pages'Length) & " >>");
      W.Object (3, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>");
      for I in Pages'Range loop
         W.Object (10 + 2 * I, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 100] /Resources << /Font << /F 3 0 R"
                   & " >> >> /Contents" & Natural'Image (11 + 2 * I) & " 0 R >>");
         W.Stream (11 + 2 * I, "", "BT /F 12 Tf 12 60 Td (" & To_String (Pages (I)) & ") Tj ET");
      end loop;
      W.Classic_Xref ("<< /Size" & Natural'Image (12 + 2 * Pages'Length) & " /Root 1 0 R >>");
      return [for B of W.Bytes => Character'Val (B)];
   end Document;

   function "+" (Text : String) return Unbounded_String renames To_Unbounded_String;
   Hits : S.Hit_Vectors.Vector;
   Covered : S.Summary;
   Many : constant String_Array (1 .. 30) := [others => +"a needle here"];
begin
   D.Create_Path (Folder & "/inner");
   D.Create_Path (Folder & "/.hidden");
   Assert (F.Write (Folder & "/a.pdf", Document ([+"nothing", +"the NEEDLE is here", +"hay"]))
           and then F.Write (Folder & "/b.pdf", Document ([+"only hay"]))
           and then F.Write (Folder & "/inner/c.pdf", Document ([+"a Needle"]))
           and then F.Write (Folder & "/.hidden/d.pdf", Document ([+"needle"]))
           and then F.Write (Folder & "/e.txt", "needle")
           and then F.Write (Folder & "/broken.pdf", "%PDF-1.7 needle, and nothing more"),
           "folder search files written");
   Assert (S.Search (Folder, "needle", Hits, Covered) = S.Done, "folder searched");
   Assert (Natural (Hits.Length) = 2, "two places found:" & Hits.Length'Image);
   Assert (D.Simple_Name (To_String (Hits (1).Path)) = "a.pdf" and then Hits (1).Page = 2
           and then To_String (Hits (1).Found) = "NEEDLE", "a.pdf's second page, as the page has it");
   Assert (D.Simple_Name (To_String (Hits (2).Path)) = "c.pdf" and then Hits (2).Page = 1,
           "the folder inside searched after the folder's own files");
   Assert (Covered.Searched = 3 and then Covered.Skipped = 1 and then Covered.Complete,
           "three PDFs searched, the damaged one not, hidden folders and other files passed over:"
           & Covered.Searched'Image & Covered.Skipped'Image);
   Assert (S.Search (Folder, "is   here", Hits, Covered) = S.Done and then Natural (Hits.Length) = 1,
           "white space matches white space");
   Assert (F.Write (Folder & "/inner/many.pdf", Document (Many)), "many places written");
   Assert (S.Search (Folder & "/inner", "needle", Hits, Covered) = S.Done
           and then Natural (Hits.Length) = 1 + S.Most_Per_File and then not Covered.Complete,
           "at most" & Natural'Image (S.Most_Per_File) & " from one file, the search marked partial:"
           & Hits.Length'Image);
   Assert (S.Search (Folder, "", Hits, Covered) = S.Bad_Query and then Hits.Is_Empty, "no text refused");
   Assert (S.Search (Folder & "/none", "needle", Hits, Covered) = S.No_Folder, "a missing folder refused");
   Assert (S.Search (Folder & "/a.pdf", "needle", Hits, Covered) = S.No_Folder, "a file is no folder");
end Check_Folder_Search;
