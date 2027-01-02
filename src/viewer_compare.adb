with Ada.Containers.Hashed_Maps;
with Ada.Containers.Indefinite_Hashed_Maps;
with Ada.Strings.Fixed;
with Ada.Strings.Hash;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Ada.Unchecked_Deallocation;
with Hostkit.Fs;
with Imagelib;
with Pdflib.Contexts;
with Pdflib.Diagnostics;
with Pdflib.Display_Lists;
with Pdflib.Pages;
with Pdflib.Text;
with Viewer_Copies;
with Viewer_Page_Files;
with Viewer_Sources;
package body Viewer_Compare is
   package Local renames Viewer_State;
   use Ada.Strings.Unbounded;
   use type Ada.Containers.Count_Type;
   use type Ada.Containers.Hash_Type;
   use type Pdflib.Status;
   use type Local.Outcome;

   --  Each distinct word text as a number, so the diff compares numbers.
   package Id_Maps is new Ada.Containers.Indefinite_Hashed_Maps
     (String, Positive, Ada.Strings.Hash, "=");
   package Id_Vectors is new Ada.Containers.Vectors (Positive, Positive);

   --  How often a word number occurs in each side of a stretch, and where it last did.
   type Tally is record
      In_Old, In_New : Natural := 0;
      At_Old, At_New : Positive := 1;
   end record;
   function Id_Hash (Item : Positive) return Ada.Containers.Hash_Type is (Ada.Containers.Hash_Type (Item));
   package Tally_Maps is new Ada.Containers.Hashed_Maps (Positive, Tally, Id_Hash, "=");

   --  The largest stretch, in compared word pairs, given an exact longest common subsequence.
   Exact_Cells : constant := 1_000_000;

   type Table is array (Natural range <>, Natural range <>) of Natural;
   type Table_Access is access Table;
   procedure Free is new Ada.Unchecked_Deallocation (Table, Table_Access);

   function Diff (Old_Words, New_Words : Word_Vectors.Vector; Complete : out Boolean) return Hunk_Vectors.Vector is
      Ids : Id_Maps.Map;
      A, B : Id_Vectors.Vector;
      Result : Hunk_Vectors.Vector;
      Full : Boolean := False;

      procedure Number (From : Word_Vectors.Vector; Into : in out Id_Vectors.Vector) is
         Position : Id_Maps.Cursor;
         Inserted : Boolean;
      begin
         for W of From loop
            Ids.Insert (To_String (W.Text), Natural (Ids.Length) + 1, Position, Inserted);
            Into.Append (Id_Maps.Element (Position));
         end loop;
      end Number;

      --  Keep one hunk, joining it to the one before when they touch.
      procedure Emit (Old_First, Old_Last, New_First, New_Last : Natural) is
      begin
         if Full then
            return;
         elsif not Result.Is_Empty and then Result.Last_Element.Old_Last + 1 = Old_First
           and then Result.Last_Element.New_Last + 1 = New_First
         then
            Result (Result.Last_Index).Old_Last := Old_Last;
            Result (Result.Last_Index).New_Last := New_Last;
         elsif Natural (Result.Length) = Most_Changes then
            Full := True;
         else
            Result.Append (Hunk'(Old_First, New_First, Old_Last, New_Last));
         end if;
      end Emit;

      procedure Section (Old_Low, Old_High, New_Low, New_High : Natural);

      --  An exact longest common subsequence; the gaps between its matches are the hunks.
      procedure Exact (Old_Low, Old_High, New_Low, New_High : Positive) is
         N : constant Natural := Old_High - Old_Low + 1;
         M : constant Natural := New_High - New_Low + 1;
         L : Table_Access := new Table (0 .. N, 0 .. M);
         I, J : Natural := 0;
         Gap_I, Gap_J : Natural := 0;

         --  L (X, Y): the longest common subsequence of the words from X and from Y on.
         procedure Fill is
         begin
            for X in 0 .. N loop
               L (X, M) := 0;
            end loop;
            for Y in 0 .. M loop
               L (N, Y) := 0;
            end loop;
            for X in reverse 0 .. N - 1 loop
               for Y in reverse 0 .. M - 1 loop
                  L (X, Y) := (if A (Old_Low + X) = B (New_Low + Y) then L (X + 1, Y + 1) + 1
                               else Natural'Max (L (X + 1, Y), L (X, Y + 1)));
               end loop;
            end loop;
         end Fill;
      begin
         Fill;
         while I < N or else J < M loop
            if I < N and then J < M and then A (Old_Low + I) = B (New_Low + J) then
               if Gap_I < I or else Gap_J < J then
                  Emit (Old_Low + Gap_I, Old_Low + I - 1, New_Low + Gap_J, New_Low + J - 1);
               end if;
               I := I + 1;
               J := J + 1;
               Gap_I := I;
               Gap_J := J;
            elsif J = M or else (I < N and then L (I + 1, J) >= L (I, J + 1)) then
               I := I + 1;
            else
               J := J + 1;
            end if;
         end loop;
         if Gap_I < N or else Gap_J < M then
            Emit (Old_Low + Gap_I, Old_High, New_Low + Gap_J, New_High);
         end if;
         Free (L);
      end Exact;

      --  Split a long stretch at the longest increasing run of words found once on each side.
      procedure Anchored (Old_Low, Old_High, New_Low, New_High : Positive) is
         Counts : Tally_Maps.Map;
         Pairs_Old, Pairs_New : Id_Vectors.Vector;
         --  Patience sorting: the pair ending the best run of each length, and each pair's predecessor.
         Tails, Before : Id_Vectors.Vector;
         Run : Id_Vectors.Vector;
         Last_Old, Last_New : Natural;

         procedure Count (Item : Positive; On_Old : Boolean; Place : Positive) is
            Position : Tally_Maps.Cursor := Counts.Find (Item);
            Inserted : Boolean;
         begin
            if not Tally_Maps.Has_Element (Position) then
               Counts.Insert (Item, (others => <>), Position, Inserted);
            end if;
            declare
               T : Tally renames Counts.Reference (Position);
            begin
               if On_Old then
                  T.In_Old := T.In_Old + 1;
                  T.At_Old := Place;
               else
                  T.In_New := T.In_New + 1;
                  T.At_New := Place;
               end if;
            end;
         end Count;

         --  The first tail whose pair lies at or after Place in the open document.
         function Tail_At (Place : Positive) return Positive is
            Low : Positive := 1;
            High : Natural := Tails.Last_Index;
         begin
            while Low <= High loop
               declare
                  Middle : constant Positive := (Low + High) / 2;
               begin
                  if Pairs_New (Tails (Middle)) < Place then
                     Low := Middle + 1;
                  else
                     High := Middle - 1;
                  end if;
               end;
            end loop;
            return Low;
         end Tail_At;
      begin
         for I in Old_Low .. Old_High loop
            Count (A (I), True, I);
         end loop;
         for I in New_Low .. New_High loop
            Count (B (I), False, I);
         end loop;
         for I in Old_Low .. Old_High loop
            declare
               T : constant Tally := Counts.Element (A (I));
            begin
               if T.In_Old = 1 and then T.In_New = 1 then
                  Pairs_Old.Append (I);
                  Pairs_New.Append (T.At_New);
               end if;
            end;
         end loop;
         Counts.Clear;
         if Pairs_Old.Is_Empty then
            Emit (Old_Low, Old_High, New_Low, New_High);
            return;
         end if;
         for P in 1 .. Pairs_Old.Last_Index loop
            declare
               Slot : constant Positive := Tail_At (Pairs_New (P));
            begin
               Before.Append ((if Slot = 1 then P else Tails (Slot - 1)));
               if Slot > Tails.Last_Index then
                  Tails.Append (P);
               else
                  Tails (Slot) := P;
               end if;
            end;
         end loop;
         declare
            P : Positive := Tails.Last_Element;
         begin
            loop
               Run.Prepend (P);
               exit when Before (P) = P;
               P := Before (P);
            end loop;
         end;
         Last_Old := Old_Low - 1;
         Last_New := New_Low - 1;
         for P of Run loop
            Section (Last_Old + 1, Pairs_Old (P) - 1, Last_New + 1, Pairs_New (P) - 1);
            Last_Old := Pairs_Old (P);
            Last_New := Pairs_New (P);
         end loop;
         Section (Last_Old + 1, Old_High, Last_New + 1, New_High);
      end Anchored;

      procedure Section (Old_Low, Old_High, New_Low, New_High : Natural) is
         Low_A : Natural := Old_Low;
         High_A : Natural := Old_High;
         Low_B : Natural := New_Low;
         High_B : Natural := New_High;
      begin
         if Full then
            return;
         end if;
         while Low_A <= High_A and then Low_B <= High_B and then A (Low_A) = B (Low_B) loop
            Low_A := Low_A + 1;
            Low_B := Low_B + 1;
         end loop;
         while Low_A <= High_A and then Low_B <= High_B and then A (High_A) = B (High_B) loop
            High_A := High_A - 1;
            High_B := High_B - 1;
         end loop;
         if Low_A > High_A or else Low_B > High_B then
            if Low_A <= High_A or else Low_B <= High_B then
               Emit (Low_A, High_A, Low_B, High_B);
            end if;
         elsif Long_Long_Integer (High_A - Low_A + 1) * Long_Long_Integer (High_B - Low_B + 1) <= Exact_Cells then
            Exact (Low_A, High_A, Low_B, High_B);
         else
            Anchored (Low_A, High_A, Low_B, High_B);
         end if;
      end Section;
   begin
      Number (Old_Words, A);
      Number (New_Words, B);
      Section (1, A.Last_Index, 1, B.Last_Index);
      Complete := not Full;
      return Result;
   end Diff;

   function Describe (Old_Words, New_Words : Word_Vectors.Vector; Hunks : Hunk_Vectors.Vector)
                      return Change_Vectors.Vector
   is
      Result : Change_Vectors.Vector;

      --  The words First .. Last joined by spaces, cut at a word to Most_Shown bytes.
      function Joined (Words : Word_Vectors.Vector; First, Last : Natural) return Unbounded_String is
         Text : Unbounded_String;
      begin
         for I in First .. Last loop
            if Length (Text) + 1 + Length (Words (I).Text) > Most_Shown then
               Append (Text, (if Length (Text) = 0 then "" else " ") & "...");
               exit;
            end if;
            Append (Text, (if Length (Text) = 0 then "" else " ") & Words (I).Text);
         end loop;
         return Text;
      end Joined;

      --  The page of word First, or of the last word when First is past the end.
      function Page_Of (Words : Word_Vectors.Vector; First : Positive) return Positive is
        (if First <= Words.Last_Index then Words (First).Page
         elsif Words.Is_Empty then 1 else Words.Last_Element.Page);

      function Quad (Page : Positive; B : Pdflib.Geometry.Rectangle) return Viewer_Text.Region is
        (Page, [(B.Lower_Left.X, B.Lower_Left.Y), (B.Upper_Right.X, B.Lower_Left.Y),
                (B.Upper_Right.X, B.Upper_Right.Y), (B.Lower_Left.X, B.Upper_Right.Y)]);

      --  A thin bar where removed words stood: before the word that follows them, or after the last word.
      function Bar (First : Positive) return Viewer_Text.Region is
         After_End : constant Boolean := First > New_Words.Last_Index;
         W : constant Word := New_Words ((if After_End then New_Words.Last_Index else First));
         X : constant Long_Float := (if After_End then W.Box.Upper_Right.X else W.Box.Lower_Left.X);
      begin
         return Quad (W.Page, ((X - 0.75, W.Box.Lower_Left.Y), (X + 0.75, W.Box.Upper_Right.Y)));
      end Bar;
   begin
      for H of Hunks loop
         declare
            C : Change;
         begin
            C.Kind := (if H.Old_Last < H.Old_First then Added elsif H.New_Last < H.New_First then Removed
                       else Changed);
            C.Page := Page_Of (New_Words, H.New_First);
            C.Other_Page := Page_Of (Old_Words, H.Old_First);
            C.Before := Joined (Old_Words, H.Old_First, H.Old_Last);
            C.After := Joined (New_Words, H.New_First, H.New_Last);
            if C.Kind = Removed then
               if not New_Words.Is_Empty then
                  C.Boxes.Append (Bar (H.New_First));
               end if;
            else
               for I in H.New_First .. Natural'Min (H.New_Last, H.New_First + Most_Boxes - 1) loop
                  C.Boxes.Append (Quad (New_Words (I).Page, New_Words (I).Box));
               end loop;
            end if;
            Result.Append (C);
         end;
      end loop;
      return Result;
   end Describe;

   function Read_Words (Doc : Pdflib.Documents.Document; Words : out Word_Vectors.Vector; Complete : out Boolean)
                        return Boolean
   is
      Log : Pdflib.Diagnostics.Diagnostic_List;
      Code : Pdflib.Status;
   begin
      Words.Clear;
      Complete := True;
      for Page in 1 .. Pdflib.Pages.Count (Doc) loop
         declare
            List : Pdflib.Display_Lists.Display_List;
            Data : Pdflib.Text.Extracted_Text;
         begin
            List.Build (Doc, Page, Log, Code, Mode => Pdflib.Display_Lists.Best_Effort, Annotations => False);
            if Code in Pdflib.Success | Pdflib.Incomplete_Rendering then
               Pdflib.Text.Extract (List, Data, Log, Code, (Include_Invisible => False, others => <>));
            end if;
            if Code not in Pdflib.Success | Pdflib.Incomplete_Rendering | Pdflib.Incomplete_Text then
               Complete := False;
            else
               --  Only the text counts: a page drawn without its fonts still gives all its words.
               Complete := Complete and then Code = Pdflib.Success and then Data.Is_Complete;
               for I in 1 .. Data.Word_Count loop
                  declare
                     W : constant Pdflib.Text.Text_Word := Data.Word (I);
                     Text : constant String := Ada.Strings.Fixed.Trim
                       (Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode
                          (Pdflib.Text.Text (Data) (W.Text_First .. W.Text_Last)), Ada.Strings.Both);
                  begin
                     if Text'Length > 0 then
                        if Natural (Words.Length) = Most_Words then
                           return False;
                        end if;
                        Words.Append (Word'(Page, W.Bounds, To_Unbounded_String (Text)));
                     end if;
                  end;
               end loop;
            end if;
         end;
      end loop;
      return True;
   end Read_Words;

   procedure Add_Drawn
     (Older, Doc : Pdflib.Documents.Document; Changes : in out Change_Vectors.Vector; Complete : in out Boolean)
   is
      Old_Count : constant Natural := Pdflib.Pages.Count (Older);
      New_Count : constant Natural := Pdflib.Pages.Count (Doc);
      Drawn_Changes : Change_Vectors.Vector;
      --  A square's state: 0 alike, 1 differing, 2 differing and already in an area.
      type Grid is array (Natural range <>, Natural range <>) of Natural range 0 .. 2;
      type Grid_Access is access Grid;
      procedure Free is new Ada.Unchecked_Deallocation (Grid, Grid_Access);
      --  One square of a grid.
      type Square is record
         X, Y : Natural := 0;
      end record;
      package Square_Vectors is new Ada.Containers.Vectors (Positive, Square);

      --  Whether R touches a box of a word change on Page.
      function Near_Words (Page : Positive; R : Pdflib.Geometry.Rectangle) return Boolean is
      begin
         for C of Changes loop
            for B of C.Boxes loop
               if B.Page = Page then
                  declare
                     Left : constant Long_Float := Long_Float'Min (Long_Float'Min (B.Box (1).X, B.Box (2).X),
                                                                   Long_Float'Min (B.Box (3).X, B.Box (4).X));
                     Right : constant Long_Float := Long_Float'Max (Long_Float'Max (B.Box (1).X, B.Box (2).X),
                                                                    Long_Float'Max (B.Box (3).X, B.Box (4).X));
                     Low : constant Long_Float := Long_Float'Min (Long_Float'Min (B.Box (1).Y, B.Box (2).Y),
                                                                  Long_Float'Min (B.Box (3).Y, B.Box (4).Y));
                     High : constant Long_Float := Long_Float'Max (Long_Float'Max (B.Box (1).Y, B.Box (2).Y),
                                                                   Long_Float'Max (B.Box (3).Y, B.Box (4).Y));
                  begin
                     if Left <= R.Upper_Right.X and then R.Lower_Left.X <= Right
                       and then Low <= R.Upper_Right.Y and then R.Lower_Left.Y <= High
                     then
                        return True;
                     end if;
                  end;
               end if;
            end loop;
         end loop;
         return False;
      end Near_Words;

      --  Keep R on Page as a drawing change, unless a word change covers it or there are enough changes.
      procedure Add (Page : Positive; R : Pdflib.Geometry.Rectangle) is
         C : Change;
      begin
         if Near_Words (Page, R) then
            return;
         elsif Changes.Length + Drawn_Changes.Length >= Most_Changes then
            Complete := False;
            return;
         end if;
         C.Kind := Drawn;
         C.Page := Page;
         C.Other_Page := Positive'Min (Page, Positive'Max (1, Old_Count));
         C.Boxes.Append (Viewer_Text.Region'
           (Page, [(R.Lower_Left.X, R.Lower_Left.Y), (R.Upper_Right.X, R.Lower_Left.Y),
                   (R.Upper_Right.X, R.Upper_Right.Y), (R.Lower_Left.X, R.Upper_Right.Y)]));
         Drawn_Changes.Append (C);
      end Add;

      --  Draw page Page of both documents and keep each area where they differ.
      procedure Compare_Page (Page : Positive) is
         Old_Picture, New_Picture : Imagelib.Image;
         Old_Ok, New_Ok : Boolean;
         Descriptor : Pdflib.Pages.Page_Descriptor;
         Log : Pdflib.Diagnostics.Diagnostic_List;
         Code : Pdflib.Status;
      begin
         Pdflib.Pages.Get (Doc, Page, Descriptor, Log, Code);
         if Code /= Pdflib.Success then
            Complete := False;
            return;
         end if;
         Viewer_Page_Files.Render (Doc, Page, New_Picture, New_Ok, Drawing_DPI);
         if Page > Old_Count then
            --  A page the other document lacks differs as a whole.
            Add (Page, ((0.0, 0.0), (Descriptor.Width, Descriptor.Height)));
            return;
         end if;
         Viewer_Page_Files.Render (Older, Page, Old_Picture, Old_Ok, Drawing_DPI);
         if not Old_Ok or else not New_Ok then
            Complete := False;
            return;
         elsif Old_Picture.Width /= New_Picture.Width or else Old_Picture.Height /= New_Picture.Height then
            Add (Page, ((0.0, 0.0), (Descriptor.Width, Descriptor.Height)));
            return;
         end if;
         declare
            W : constant Natural := New_Picture.Width;
            H : constant Natural := New_Picture.Height;
            --  Pixels per point across and down, as the page was drawn.
            Across : constant Long_Float := Long_Float (W) / Long_Float'Max (1.0, Descriptor.Width);
            Down : constant Long_Float := Long_Float (H) / Long_Float'Max (1.0, Descriptor.Height);
            Columns : constant Natural := (W + Cell - 1) / Cell;
            Rows : constant Natural := (H + Cell - 1) / Cell;
            Squares : Grid_Access := new Grid (0 .. Natural'Max (1, Columns) - 1, 0 .. Natural'Max (1, Rows) - 1);
            Pending : Square_Vectors.Vector;
         begin
            Squares.all := [others => [others => 0]];
            for Y in 0 .. H - 1 loop
               for X in 0 .. W - 1 loop
                  declare
                     At_Pixel : constant Natural := (Y * W + X) * 4;
                  begin
                     for Channel in 0 .. 2 loop
                        if abs (Integer (Old_Picture.Pixels.Element (At_Pixel + Channel))
                                - Integer (New_Picture.Pixels.Element (At_Pixel + Channel))) > Tolerance
                        then
                           Squares (X / Cell, Y / Cell) := 1;
                        end if;
                     end loop;
                  end;
               end loop;
            end loop;
            --  Squares at most one square apart form one area.
            for Start_X in Squares'Range (1) loop
               for Start_Y in Squares'Range (2) loop
                  if Squares (Start_X, Start_Y) = 1 then
                     declare
                        Left, Right : Natural := Start_X;
                        Top, Bottom : Natural := Start_Y;
                     begin
                        Squares (Start_X, Start_Y) := 2;
                        Pending.Clear;
                        Pending.Append (Square'(Start_X, Start_Y));
                        while not Pending.Is_Empty loop
                           declare
                              S : constant Square := Pending.Last_Element;
                           begin
                              Pending.Delete_Last;
                              Left := Natural'Min (Left, S.X);
                              Right := Natural'Max (Right, S.X);
                              Top := Natural'Min (Top, S.Y);
                              Bottom := Natural'Max (Bottom, S.Y);
                              for NX in Integer'Max (Squares'First (1), S.X - 2)
                                .. Integer'Min (Squares'Last (1), S.X + 2)
                              loop
                                 for NY in Integer'Max (Squares'First (2), S.Y - 2)
                                   .. Integer'Min (Squares'Last (2), S.Y + 2)
                                 loop
                                    if Squares (NX, NY) = 1 then
                                       Squares (NX, NY) := 2;
                                       Pending.Append (Square'(NX, NY));
                                    end if;
                                 end loop;
                              end loop;
                           end;
                        end loop;
                        --  Pixels run down from the page's top; page space runs up from its bottom.
                        Add (Page, ((Long_Float (Left * Cell) / Across,
                                     Descriptor.Height - Long_Float (Natural'Min (H, (Bottom + 1) * Cell)) / Down),
                                    (Long_Float (Natural'Min (W, (Right + 1) * Cell)) / Across,
                                     Descriptor.Height - Long_Float (Top * Cell) / Down)));
                     end;
                  end if;
               end loop;
            end loop;
            Free (Squares);
         end;
      end Compare_Page;

      Merged : Change_Vectors.Vector;
      Next : Positive := 1;
   begin
      for Page in 1 .. New_Count loop
         if Page > Most_Drawn_Pages then
            Complete := False;
            exit;
         end if;
         Compare_Page (Page);
      end loop;
      --  Both lists are in page order; on one page the word changes come first.
      for C of Changes loop
         while Next <= Drawn_Changes.Last_Index and then Drawn_Changes (Next).Page < C.Page loop
            Merged.Append (Drawn_Changes (Next));
            Next := Next + 1;
         end loop;
         Merged.Append (C);
      end loop;
      for I in Next .. Drawn_Changes.Last_Index loop
         Merged.Append (Drawn_Changes (I));
      end loop;
      Changes := Merged;
   end Add_Drawn;

   function Compare
     (Source : String; Digest : Viewer_Sessions.Fingerprint; Repair : Boolean; Other : String;
      Changes : out Change_Vectors.Vector; Complete : out Boolean) return Viewer_State.Outcome
   is
      Input, Extra : aliased Viewer_Sources.File;
      Library, Extra_Library : Pdflib.Contexts.Context;
      Doc, Older : Pdflib.Documents.Document;
      Check : Local.Outcome;
      Result : Pdflib.Status := Pdflib.IO_Error;
      Canonical : constant String := (if Hostkit.Fs.Is_Link (Other) then "" else Hostkit.Fs.Canonical_Path (Other));
      Old_Words, New_Words : Word_Vectors.Vector;
      Old_Whole, New_Whole, Diffed : Boolean;
   begin
      Changes.Clear;
      Complete := False;
      Viewer_Copies.Open (Source, Digest, Input, Library, Doc, Check, Repair => Repair);
      if Check /= Local.Ready then
         return Check;
      end if;
      if Canonical /= "" then
         Extra.Acquire (Canonical, Result);
      end if;
      if Result = Pdflib.Success then
         Extra_Library.Create (Result => Result);
      end if;
      if Result = Pdflib.Success then
         Older.Open_Source (Extra'Unchecked_Access, Extra_Library, Result, Repair => True);
      end if;
      if Result = Pdflib.Success and then Viewer_Copies.Standard_Fonts /= "" then
         --  The same fonts as the open document, so a page drawn alike in both compares alike.
         declare
            Fonts : Pdflib.Status;
         begin
            Older.Set_Standard_Font_Directory (Viewer_Copies.Standard_Fonts, Fonts);
         end;
      end if;
      if Result in Pdflib.Invalid_Document | Pdflib.Unsupported_Feature | Pdflib.Encrypted_Document
        | Pdflib.Password_Required
      then
         return Local.Refused;
      elsif Result /= Pdflib.Success then
         return Local.Failed;
      elsif not Read_Words (Older, Old_Words, Old_Whole) or else not Read_Words (Doc, New_Words, New_Whole) then
         return Local.Refused;
      end if;
      Changes := Describe (Old_Words, New_Words, Diff (Old_Words, New_Words, Diffed));
      Complete := Old_Whole and then New_Whole and then Diffed;
      Add_Drawn (Older, Doc, Changes, Complete);
      return Local.Ready;
   end Compare;
end Viewer_Compare;
