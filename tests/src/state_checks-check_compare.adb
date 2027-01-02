with Ada.Containers;
with Pdflib.Testing.Writer;
with Pdflib.Text;
with Viewer_Compare;
separate (State_Checks)
--  Comparing versions: the diff of word lists, short and long enough to be split at unique words, the cap on
--  changes, the changes' kinds, pages, text and boxes, two real PDFs compared without being written, and their
--  drawing compared.
procedure Check_Compare is
   package C renames Viewer_Compare;
   use type C.Change_Kind;
   use type Ada.Containers.Count_Type;
   Older : constant String := Temp & "/compare-old.pdf";
   Newer : constant String := Temp & "/compare-new.pdf";

   --  The words of Text, separated by spaces, all on page Page.
   function Words (Text : String; Page : Positive := 1) return C.Word_Vectors.Vector is
      Result : C.Word_Vectors.Vector;
      First : Positive := Text'First;
   begin
      for I in Text'Range loop
         if Text (I) = ' ' or else I = Text'Last then
            declare
               Last : constant Natural := (if Text (I) = ' ' then I - 1 else I);
               X : constant Long_Float := Long_Float (Result.Length) * 20.0;
            begin
               if Last >= First then
                  Result.Append (C.Word'(Page, ((X, 10.0), (X + 18.0, 22.0)),
                                         To_Unbounded_String (Text (First .. Last))));
               end if;
            end;
            First := I + 1;
         end if;
      end loop;
      return Result;
   end Words;

   --  N numbered words, every Step-th one replaced when Changed.
   function Many (N : Positive; Changed : Boolean; Step : Positive := 1) return C.Word_Vectors.Vector is
      Result : C.Word_Vectors.Vector;
   begin
      for I in 1 .. N loop
         Result.Append (C.Word'(1, ((0.0, 0.0), (1.0, 1.0)),
                         To_Unbounded_String ((if Changed and then I mod Step = 0 then "z" else "w") & I'Image)));
      end loop;
      return Result;
   end Many;

   function Diffed (Old_Text, New_Text : String) return C.Hunk_Vectors.Vector is
      Complete : Boolean;
      Result : constant C.Hunk_Vectors.Vector := C.Diff (Words (Old_Text), Words (New_Text), Complete);
   begin
      Assert (Complete, "short diff complete");
      return Result;
   end Diffed;

   --  A PDF whose first two pages show First and Second, the first with Mark drawn after its words, and a third,
   --  blank page when Blank_Third.
   function Document (First, Second : String; Mark : String := ""; Blank_Third : Boolean := False) return String is
      W : Pdflib.Testing.Writer.Writer;
      Page : constant String := "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 100] "
        & "/Resources << /Font << /F 7 0 R >> >> /Contents ";
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, (if Blank_Third then "<< /Type /Pages /Kids [3 0 R 4 0 R 8 0 R] /Count 3 >>"
                    else "<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>"));
      W.Object (3, Page & "5 0 R >>");
      W.Object (4, Page & "6 0 R >>");
      W.Stream (5, "", "BT /F 12 Tf 12 60 Td (" & First & ") Tj ET " & Mark);
      W.Stream (6, "", "BT /F 12 Tf 12 60 Td (" & Second & ") Tj ET");
      W.Object (7, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>");
      if Blank_Third then
         W.Object (8, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 100] >>");
         W.Classic_Xref ("<< /Size 9 /Root 1 0 R >>");
      else
         W.Classic_Xref ("<< /Size 8 /Root 1 0 R >>");
      end if;
      return [for B of W.Bytes => Character'Val (B)];
   end Document;

   procedure Check_Short is
      H : C.Hunk_Vectors.Vector := Diffed ("a b c d", "a b c d");
   begin
      Assert (H.Is_Empty, "same words, no change");
      H := Diffed ("a b c d", "a b x c d");
      Assert (H.Length = 1 and then H (1).Old_First = 3 and then H (1).Old_Last = 2 and then H (1).New_First = 3
              and then H (1).New_Last = 3, "one word added");
      H := Diffed ("a b c d", "a d");
      Assert (H.Length = 1 and then H (1).Old_First = 2 and then H (1).Old_Last = 3 and then H (1).New_First = 2
              and then H (1).New_Last = 1, "two words removed");
      H := Diffed ("the lazy dog sleeps here", "the lazy cat sleeps there");
      Assert (H.Length = 2 and then H (1).Old_First = 3 and then H (1).New_Last = 3
              and then H (2).Old_First = 5 and then H (2).New_First = 5, "two words changed");
      H := Diffed ("", "new words");
      Assert (H.Length = 1 and then H (1).New_Last = 2, "everything added");
   end Check_Short;

   --  3000 words a side is past the exact table, so the diff splits at unique words first.
   procedure Check_Long is
      Old_Words : constant C.Word_Vectors.Vector := Many (3_000, False);
      New_Words : C.Word_Vectors.Vector := Many (3_000, False);
      Complete : Boolean;
      H : C.Hunk_Vectors.Vector;
   begin
      New_Words (500).Text := To_Unbounded_String ("changed");
      New_Words.Delete (2_500);
      H := C.Diff (Old_Words, New_Words, Complete);
      Assert (Complete and then H.Length = 2, "long diff found two changes");
      Assert (H (1).Old_First = 500 and then H (1).Old_Last = 500 and then H (1).New_First = 500,
              "long diff change");
      Assert (H (2).Old_First = 2_500 and then H (2).Old_Last = 2_500 and then H (2).New_Last < H (2).New_First,
              "long diff removal");
      H := C.Diff (Many (10_000, False), Many (10_000, True, 2), Complete);
      Assert (not Complete and then Natural (H.Length) = C.Most_Changes, "changes capped");
   end Check_Long;

   procedure Check_Describe is
      Old_Words : constant C.Word_Vectors.Vector := Words ("one two three four five");
      New_Words : constant C.Word_Vectors.Vector := Words ("one two 3 four five six");
      Complete : Boolean;
      Found : constant C.Change_Vectors.Vector :=
        C.Describe (Old_Words, New_Words, C.Diff (Old_Words, New_Words, Complete));
      Gone : constant C.Change_Vectors.Vector :=
        C.Describe (Words ("keep drop keep2"), Words ("keep keep2"),
                    C.Diff (Words ("keep drop keep2"), Words ("keep keep2"), Complete));
   begin
      Assert (Found.Length = 2 and then Found (1).Kind = C.Changed and then Found (1).Before = "three"
              and then Found (1).After = "3" and then Found (2).Kind = C.Added and then Found (2).After = "six",
              "changes described");
      Assert (Found (1).Boxes.Length = 1 and then Found (1).Boxes (1).Box (1).X = 40.0, "changed word's box");
      Assert (Gone.Length = 1 and then Gone (1).Kind = C.Removed and then Gone (1).Before = "drop"
              and then Gone (1).Boxes.Length = 1 and then abs (Gone (1).Boxes (1).Box (1).X - 19.25) < 0.01,
              "removed words' bar before the next word");
   end Check_Describe;

   procedure Check_Files is
      Changes : C.Change_Vectors.Vector;
      Complete : Boolean;
      Before_Old, Before_New : Snapshot;
   begin
      Assert (F.Write (Older, Document ("The quick brown fox jumps over the lazy dog", "Second page words"))
              and then F.Write (Newer, Document ("The quick brown fox jumps over the lazy cat",
                                                 "Second page with new words")), "compare fixtures");
      Before_Old := Inspect (Older);
      Before_New := Inspect (Newer);
      Assert (C.Compare (Newer, Before_New.Digest, False, Older, Changes, Complete) = Ready and then Complete,
              "files compared");
      Assert (Changes.Length = 2, "two changes between the files");
      Assert (Changes (1).Kind = C.Changed and then Changes (1).Page = 1 and then Changes (1).Before = "dog"
              and then Changes (1).After = "cat" and then not Changes (1).Boxes.Is_Empty, "first file change");
      Assert (Changes (2).Kind = C.Added and then Changes (2).Page = 2 and then Changes (2).Other_Page = 2
              and then Changes (2).After = "with new", "second file change");
      Assert (C.Compare (Newer, Before_New.Digest, False, Newer, Changes, Complete) = Ready and then Changes.Is_Empty,
              "a file matches itself");
      Assert (C.Compare (Newer, Before_Old.Digest, False, Older, Changes, Complete) = Refused,
              "a changed source is refused");
      Assert (C.Compare (Newer, Before_New.Digest, False, Temp & "/missing.pdf", Changes, Complete) /= Ready,
              "a missing other file is not compared");
      Assert (Inspect (Older).Digest = Before_Old.Digest and then Inspect (Newer).Digest = Before_New.Digest,
              "neither file written");
   end Check_Files;

   --  The same words with a box drawn beside them, and a blank page added: both are drawing changes, in page
   --  order after the word changes of their page, located where they differ.
   procedure Check_Drawn is
      Plain : constant String := Temp & "/compare-plain.pdf";
      Marked : constant String := Temp & "/compare-marked.pdf";
      Words_1 : constant String := "The quick brown fox";
      Changes : C.Change_Vectors.Vector;
      Complete : Boolean;
      Marked_Digest : Viewer_Sessions.Fingerprint;
   begin
      Assert (F.Write (Plain, Document (Words_1, "Second page words"))
              and then F.Write (Marked, Document (Words_1, "Second page more words", "0 0 1 rg 200 10 40 30 re f",
                                                  Blank_Third => True)), "drawing fixtures");
      Marked_Digest := Inspect (Marked).Digest;
      Assert (C.Compare (Marked, Marked_Digest, False, Plain, Changes, Complete) = Ready and then Complete,
              "drawings compared");
      Assert (Changes.Length = 3, "a box, a word and a page:" & Changes.Length'Image);
      Assert (Changes (1).Kind = C.Drawn and then Changes (1).Page = 1 and then Changes (1).Before = ""
              and then Changes (1).After = "" and then Changes (1).Boxes.Length = 1, "the box is drawn differently");
      declare
         B : constant Pdflib.Text.Quad := Changes (1).Boxes (1).Box;
      begin
         --  To within a pixel at Drawing_DPI: an edge pixel drawn only in part may match.
         Assert (B (1).X in 190.0 .. 201.5 and then B (3).X in 238.5 .. 250.0 and then B (1).Y in 0.0 .. 11.5
                 and then B (3).Y in 38.5 .. 50.0,
                 "the change covers the box:" & B (1).X'Image & B (1).Y'Image & B (3).X'Image & B (3).Y'Image);
      end;
      Assert (Changes (2).Kind = C.Added and then Changes (2).Page = 2 and then Changes (2).After = "more",
              "the moved words count only as the added word");
      Assert (Changes (3).Kind = C.Drawn and then Changes (3).Page = 3 and then Changes (3).Other_Page = 2
              and then Changes (3).Boxes (1).Box (3).X = 300.0 and then Changes (3).Boxes (1).Box (3).Y = 100.0,
              "the added page differs as a whole");
      Assert (C.Compare (Marked, Marked_Digest, False, Marked, Changes, Complete) = Ready and then Changes.Is_Empty,
              "a drawing matches itself");
   end Check_Drawn;
begin
   Check_Short;
   Check_Long;
   Check_Describe;
   Check_Files;
   Check_Drawn;
end Check_Compare;
