with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with Ada.Strings.Maps;
with Hostkit.Fs;
with Hostkit.Metadata;
with Viewer_Page_Moves;
with Viewer_Sessions;
with Pdflib.Contexts;
with Pdflib.Documents;
with Pdflib.Geometry;
with Pdflib.Pages;
with Pdflib.Security;
with Viewer_Copies;
with Viewer_Sources;

package body Viewer_Page_Copies is

   package Copies renames Pdflib.Page_Copies;
   package Position_Sets is new Ada.Containers.Ordered_Sets (Positive);
   package Local renames Viewer_State;
   use type Pdflib.Status;
   use type Local.Outcome;
   use type Copies.Source_Number;
   use type Copies.Quarter_Turns;
   use type Hostkit.Fs.Entry_Kind;

   --  A number of up to six digits, or 0.
   function Number (Part : String) return Natural is
     (if Part'Length in 1 .. 6 and then (for all C of Part => C in '0' .. '9') then Natural'Value (Part) else 0);

   --  The quarter turns Text names ("0", "90", "180", "270" or "-90"), or 4 when it names none.
   function Turns (Text : String) return Natural is
     (if Text = "0" then 0 elsif Text = "90" then 1 elsif Text = "180" then 2
      elsif Text = "270" or else Text = "-90" then 3 else 4);

   --  The source the prefix Prefix (before ":") names, or 0: "" and "1" the open document, "2" the other one of a
   --  merge.
   function Source_Of (Prefix : String; Merging : Boolean) return Natural is
     (if Prefix = "" or else Prefix = "1" then 1 elsif Prefix = "2" and then Merging then 2 else 0);

   --  The page or range Text names, such as "3", "1-2", "9-7" or "4-": High is Low for a page and 0 for an open
   --  end; Low is 0 when Text names none.
   procedure Range_Of (Text : String; Low, High : out Natural) is
      Dash : constant Natural := Ada.Strings.Fixed.Index (Text, "-");
   begin
      Low := Number (Text (Text'First .. (if Dash = 0 then Text'Last else Dash - 1)));
      High := (if Dash = 0 then Low elsif Dash = Text'Last then 0 else Number (Text (Dash + 1 .. Text'Last)));
      if Dash > 0 and then Dash < Text'Last and then High = 0 then
         Low := 0;
      end if;
   end Range_Of;

   --  The entry Part reads as, Valid False when it does not.
   procedure Entry_Of (Part : String; Count : Positive; Merging : Boolean; Item : out Page_Entry; Valid : out Boolean)
   is
      At_Sign : constant Natural := Ada.Strings.Fixed.Index (Part, "@");
      Colon : constant Natural := Ada.Strings.Fixed.Index (Part, ":");
      Last : constant Natural := (if At_Sign = 0 then Part'Last else At_Sign - 1);
      Turn : constant String := (if At_Sign = 0 then "0" else Part (At_Sign + 1 .. Part'Last));
      Source : constant Natural := Source_Of (Part (Part'First .. Colon - 1), Merging);
      Low, High : Natural := 0;
   begin
      Item := (others => <>);
      if Part = "b" or else Part = "B" then
         Item.Blank := True;
         Valid := True;
         return;
      end if;
      if Source > 0 and then Colon < Last and then Turns (Turn) <= 3 then
         Range_Of (Part ((if Colon = 0 then Part'First else Colon + 1) .. Last), Low, High);
      end if;
      Valid := Low > 0 and then (Source = 2 or else (Low <= Count and then High <= Count));
      if Valid then
         Item := (Source => Copies.Source_Number (Source), Low => Low,
                  High => (if High = 0 and then Source = 1 then Count else High),
                  Turn => Copies.Quarter_Turns (Turns (Turn)), Blank => False);
      end if;
   end Entry_Of;

   function Read (Text : String; Count : Positive; Merging : Boolean; Entries : out Entry_Vectors.Vector)
                  return Boolean
   is
      Separators : constant Ada.Strings.Maps.Character_Set := Ada.Strings.Maps.To_Set (",;");
      Clean : String (1 .. Text'Length);
      Last : Natural := 0;
      From : Positive := 1;
      Item : Page_Entry;
      Valid : Boolean;
   begin
      Entries.Clear;
      for C of Text loop
         if C /= ' ' then
            Last := Last + 1;
            Clean (Last) := C;
         end if;
      end loop;
      while Last > 0 loop
         declare
            Stop : constant Natural := Ada.Strings.Fixed.Index (Clean (From .. Last), Separators);
            To : constant Natural := (if Stop = 0 then Last else Stop - 1);
         begin
            Entry_Of (Clean (From .. To), Count, Merging, Item, Valid);
            if not Valid or else (Stop > 0 and then Stop = Last) or else Natural (Entries.Length) >= Copies.Max_Pages
            then
               Entries.Clear;
               return False;
            end if;
            Entries.Append (Item);
            exit when Stop = 0;
            From := Stop + 1;
         end;
      end loop;
      return not Entries.Is_Empty;
   end Read;

   function Expand
     (Entries : Entry_Vectors.Vector; Count, Other_Count : Natural; Pages : out Copies.Choice_Vectors.Vector)
      return Boolean
   is
      Counts : constant array (Copies.Source_Number) of Natural := [Count, Other_Count];
      Seen : array (Copies.Source_Number) of Position_Sets.Set;

      function Add (Item : Page_Entry; Page : Positive) return Boolean is
      begin
         if Page > Counts (Item.Source) or else Seen (Item.Source).Contains (Page)
           or else Natural (Pages.Length) >= Copies.Max_Pages
         then
            return False;
         end if;
         Seen (Item.Source).Insert (Page);
         Pages.Append (Copies.Page_Choice'(Source => Item.Source, Page => Page, Turn => Item.Turn, others => <>));
         return True;
      end Add;
   begin
      Pages.Clear;
      for Item of Entries loop
         declare
            High : constant Natural := (if Item.High = 0 then Counts (Item.Source) else Item.High);
         begin
            if Item.Blank then
               if Natural (Pages.Length) >= Copies.Max_Pages then
                  Pages.Clear;
                  return False;
               end if;
               Pages.Append (Copies.Page_Choice'(Blank => True, others => <>));
            elsif High = 0 then
               Pages.Clear;
               return False;
            else
               for P in Natural'Min (Item.Low, High) .. Natural'Max (Item.Low, High) loop
                  if not Add (Item, (if Item.Low <= High then P else Item.Low + High - P)) then
                     Pages.Clear;
                     return False;
                  end if;
               end loop;
            end if;
         end;
      end loop;
      return not Pages.Is_Empty;
   end Expand;

   function Parse (Text : String; Count : Positive; Pages : out Copies.Choice_Vectors.Vector) return Boolean is
      Entries : Entry_Vectors.Vector;
   begin
      Pages.Clear;
      return Read (Text, Count, False, Entries) and then Expand (Entries, Count, 0, Pages);
   end Parse;

   function Image (Pages : Copies.Choice_Vectors.Vector) return String is
      use Ada.Strings.Unbounded;
      Result : Unbounded_String;
      I : Positive := 1;

      function Digits_Of (N : Natural) return String is
         Text : constant String := N'Image;
      begin
         return Text (Text'First + 1 .. Text'Last);
      end Digits_Of;

      --  Whether Pages (J) follows Pages (J - 1) one page up (Step 1) or down (Step -1).
      function Follows (J : Positive; Step : Integer) return Boolean is
        (not Pages (J).Blank and then not Pages (J - 1).Blank and then Pages (J).Source = Pages (J - 1).Source
         and then Pages (J).Turn = Pages (J - 1).Turn and then Pages (J).Page = Pages (J - 1).Page + Step);
   begin
      while I <= Pages.Last_Index loop
         declare
            Step : constant Integer :=
              (if I < Pages.Last_Index and then Follows (I + 1, 1) then 1
               elsif I < Pages.Last_Index and then Follows (I + 1, -1) then -1 else 0);
            J : Positive := I;
         begin
            while Step /= 0 and then J < Pages.Last_Index and then Follows (J + 1, Step) loop
               J := J + 1;
            end loop;
            Append (Result, (if I > 1 then ", " else "")
                    & (if Pages (I).Blank then "b" else (if Pages (I).Source = 2 then "2:" else "")
                    & Digits_Of (Pages (I).Page) & (if J > I then "-" & Digits_Of (Pages (J).Page) else "")
                    & (if Pages (I).Turn > 0 then "@" & Digits_Of (90 * Natural (Pages (I).Turn)) else "")));
            I := J + 1;
         end;
      end loop;
      return To_String (Result);
   end Image;

   function Before (A, B : Copies.Page_Choice) return Boolean is (A.Page < B.Page);

   function Kept
     (Order : Copies.Choice_Vectors.Vector; Count : Natural; Left_Out : Page_Sets.Set;
      Blanks : Blank_Counts.Map := Blank_Counts.Empty_Map) return Copies.Choice_Vectors.Vector
   is
      Result : Copies.Choice_Vectors.Vector;
      --  Page C unless it is left out, then the blank pages after it.
      procedure Add (C : Copies.Page_Choice) is
      begin
         if not Left_Out.Contains (C.Page) then
            Result.Append (C);
         end if;
         if Blanks.Contains (C.Page) then
            Result.Append (Copies.Page_Choice'(Blank => True, others => <>), Ada.Containers.Count_Type
              (Blanks.Element (C.Page)));
         end if;
      end Add;
   begin
      if Blanks.Contains (0) then
         Result.Append (Copies.Page_Choice'(Blank => True, others => <>),
                        Ada.Containers.Count_Type (Blanks.Element (0)));
      end if;
      if Natural (Order.Length) = Count then
         for C of Order loop
            Add (C);
         end loop;
      else
         for P in 1 .. Count loop
            Add (Copies.Page_Choice'(Source => 1, Page => P, Turn => 0, others => <>));
         end loop;
      end if;
      --  Only blank pages make no new PDF.
      if (for all C of Result => C.Blank) then
         Result.Clear;
      end if;
      return Result;
   end Kept;

   function Runs (Crops : Copies.Choice_Vectors.Vector) return Viewer_State.Page_Crops.Vector is
      use type Pdflib.Geometry.Rectangle;
      package Sorting is new Copies.Choice_Vectors.Generic_Sorting ("<" => Before);
      Sorted : Copies.Choice_Vectors.Vector := Crops;
      Result : Viewer_State.Page_Crops.Vector;
   begin
      Sorting.Sort (Sorted);
      for C of Sorted loop
         if not Result.Is_Empty and then Result.Last_Element.Last + 1 = C.Page
           and then Result.Last_Element.Box = C.Crop
         then
            Result (Result.Last_Index).Last := C.Page;
         else
            Result.Append (Viewer_State.Page_Crop'(First => C.Page, Last => C.Page, Box => C.Crop));
         end if;
      end loop;
      return Result;
   end Runs;

   function Pages_Of (Crops : Viewer_State.Page_Crops.Vector) return Copies.Choice_Vectors.Vector is
      Result : Copies.Choice_Vectors.Vector;
   begin
      for R of Crops loop
         for P in R.First .. R.Last loop
            Result.Append (Copies.Page_Choice'(Source => 1, Page => P, Turn => 0, Cropped => True, Crop => R.Box,
                                               others => <>));
         end loop;
      end loop;
      return Result;
   end Pages_Of;

   function All_Pages (Count : Positive) return String is
      Image : constant String := Count'Image;
   begin
      return (if Count = 1 then "1" else "1-" & Image (Image'First + 1 .. Image'Last));
   end All_Pages;

   --  Whether Path may be written: it may be neither source nor in the private directory.
   function Target (Store : Viewer_Files.Owner; Source, Other, Path : String; Replace : Boolean)
                    return Local.Outcome is
      Check : constant Local.Outcome := Local.Target (Store, Source, Path, "pdf", Replace);
   begin
      return (if Check = Local.Ready and then Other /= "" then Local.Target (Store, Other, Path, "pdf", Replace)
              else Check);
   end Target;

   --  Gives each page of source Source in Pages the crop box Crops has for it.
   procedure Apply_Crops
     (Pages : in out Copies.Choice_Vectors.Vector; Crops : Copies.Choice_Vectors.Vector; Source : Copies.Source_Number)
   is
   begin
      for C of Pages loop
         for K of Crops loop
            if not C.Blank and then C.Source = Source and then K.Page = C.Page then
               C.Cropped := True;
               C.Crop := K.Crop;
            end if;
         end loop;
      end loop;
   end Apply_Crops;

   --  Gives each blank page of Pages the size of the page before it, or after it when it comes first, as First or
   --  Second shows it; Letter when there is none.
   procedure Size_Blanks (Pages : in out Copies.Choice_Vectors.Vector; First, Second : Pdflib.Documents.Document) is
      Neighbour : Natural := 0;
      function Size_Of (C : Copies.Page_Choice) return Pdflib.Geometry.Point is
         Page : Pdflib.Pages.Page_Descriptor;
         Result : Pdflib.Status;
         function Side (Length : Long_Float) return Pdflib.Geometry.Coordinate is
           (Pdflib.Geometry.Coordinate (Long_Float'Max (Copies.Min_Blank, Long_Float'Min (Copies.Max_Blank, Length))));
      begin
         Pdflib.Pages.Get ((if C.Source = 1 then First else Second), C.Page, Page, Result);
         return (if Result = Pdflib.Success then (Side (Page.Width), Side (Page.Height)) else (612.0, 792.0));
      end Size_Of;
   begin
      for I in 1 .. Pages.Last_Index loop
         if not Pages (I).Blank then
            Neighbour := I;
         elsif Neighbour > 0 then
            Pages (I).Size := Size_Of (Pages (Neighbour));
         else
            for J in I + 1 .. Pages.Last_Index loop
               if not Pages (J).Blank then
                  Pages (I).Size := Size_Of (Pages (J));
                  exit;
               end if;
            end loop;
         end if;
      end loop;
   end Size_Blanks;

   --  Writes the pages of Source, and of Other when given, to Path, created with Mode.
   function Write_Copy
     (Value : Viewer_State.Snapshot; Source, Other, Path : String;
      Pages : Copies.Choice_Vectors.Vector; Replace : Boolean; List : String;
      Crops : Copies.Choice_Vectors.Vector; Outline : Viewer_Outline_Edits.Item_Vectors.Vector;
      Edited : Boolean; Other_Crops : Copies.Choice_Vectors.Vector; Mode : Natural;
      Need : Viewer_Copies.Change := Viewer_Copies.Assemble; Given : access constant Pdflib.Security.Protection := null;
      Stamp : Copies.Stamping := (others => <>))
      return Viewer_State.Outcome
   is
      Check : Local.Outcome;
      Input, Extra : aliased Viewer_Sources.File;
      Library, Extra_Library : Pdflib.Contexts.Context;
      Doc, Appended : Pdflib.Documents.Document;
      Written : Pdflib.Status := Pdflib.Success;
      Present : constant Boolean := not Hostkit.Fs.Entry_Is_Absent (Path);
      Chosen : Copies.Choice_Vectors.Vector := (if Other = "" then Pages else Copies.Choice_Vectors.Empty_Vector);
      Lock : aliased Pdflib.Security.Protection;
      Sealed : constant access constant Pdflib.Security.Protection := (if Given = null then Lock'Access else Given);

      --  The document to append, from its real path, repaired when the open document was.
      procedure Open_Other is
         Canonical : constant String :=
           (if Hostkit.Fs.Is_Link (Other) then "" else Hostkit.Fs.Canonical_Path (Other));
         Result : Pdflib.Status := Pdflib.IO_Error;
      begin
         if Canonical /= "" then
            Extra.Acquire (Canonical, Result);
         end if;
         if Result = Pdflib.Success then
            Extra_Library.Create (Result => Result);
         end if;
         if Result = Pdflib.Success then
            Appended.Open_Source (Extra'Unchecked_Access, Extra_Library, Result, Repair => Value.Repair);
         end if;
         --  An encrypted document that opens without a password would lose its protection in the copy.
         if Result = Pdflib.Success and then Pdflib.Security.Info (Appended).Encrypted
           and then not Pdflib.Security.Info (Appended).Owner_Access
         then
            Result := Pdflib.Password_Required;
         end if;
         Check :=
           (if Result in Pdflib.Invalid_Document | Pdflib.Unsupported_Feature | Pdflib.Encrypted_Document
               | Pdflib.Password_Required then Local.Refused
            elsif Result /= Pdflib.Success then Local.Failed
            else Local.Ready);
      end Open_Other;

      procedure Fill (Put : not null access procedure (Data : String); Ok : out Boolean) is
         procedure Emit (Data : Pdflib.Byte_Array) is
            Text : String (1 .. Data'Length);
         begin
            for I in Text'Range loop
               Text (I) := Character'Val (Data (Data'First + I - 1));
            end loop;
            Put (Text);
         end Emit;
      begin
         Copies.Write (Doc, (if Other = "" then Doc else Appended), Chosen, Emit'Access, Written,
                       Outline => (if Edited then Viewer_Outline_Edits.For_Copy (Outline, Chosen)
                                   else Copies.Outline_Vectors.Empty_Vector),
                       Replace_Outline => Edited, Protect => Sealed, Stamp => Stamp);
         Ok := Written = Pdflib.Success;
      end Fill;
      --  The pages List names of the source and the other document, or every page of both without a list.
      procedure Choose_Listed is
         Entries : Entry_Vectors.Vector;
         Count : constant Natural := Pdflib.Pages.Count (Doc);
      begin
         if Count = 0 or else not Read ((if List = "" then All_Pages (Count) & ", 2:1-" else List), Count, True,
                                        Entries)
           or else not Expand (Entries, Count, Pdflib.Pages.Count (Appended), Chosen)
         then
            Check := Local.Refused;
         end if;
      end Choose_Listed;
   begin
      Viewer_Copies.Open (Source, Value.Digest, Input, Library, Doc, Check, Repair => Value.Repair, Unlock => True,
                          Lock => Lock'Access);
      if Check = Local.Ready and then not Viewer_Copies.May (Doc, Need) then
         Check := Local.Refused;
      end if;
      if Check = Local.Ready and then Other = "" and then Chosen.Is_Empty then
         for I in 1 .. Pdflib.Pages.Count (Doc) loop
            Chosen.Append (Copies.Page_Choice'(Source => 1, Page => I, others => <>));
         end loop;
      end if;
      if Check = Local.Ready and then Other /= "" then
         Open_Other;
         if Check = Local.Ready then
            Choose_Listed;
         end if;
      end if;
      Apply_Crops (Chosen, Crops, 1);
      Apply_Crops (Chosen, Other_Crops, 2);
      if Check = Local.Ready then
         Size_Blanks (Chosen, Doc, (if Other = "" then Doc else Appended));
      end if;
      if Check /= Local.Ready then
         return Check;
      elsif Viewer_Files.Write_Parts (Path, Present and then Replace, Fill'Access, Mode => Mode) then
         return Local.Ready;
      end if;
      return (if Written in Pdflib.Unsupported_Feature | Pdflib.Invalid_Argument | Pdflib.Resource_Limit_Exceeded
              then Local.Refused else Local.Failed);
   end Write_Copy;

   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Other, Path : String;
      Pages : Copies.Choice_Vectors.Vector; Replace : Boolean; List : String := "";
      Crops : Copies.Choice_Vectors.Vector := Copies.Choice_Vectors.Empty_Vector;
      Outline : Viewer_Outline_Edits.Item_Vectors.Vector := Viewer_Outline_Edits.Item_Vectors.Empty_Vector;
      Edited : Boolean := False;
      Other_Crops : Copies.Choice_Vectors.Vector := Copies.Choice_Vectors.Empty_Vector)
      return Viewer_State.Outcome
   is
      Check : Local.Outcome;
   begin
      if Other = "" and then Pages.Is_Empty then
         return Local.Refused;
      end if;
      Check := Target (Store, Source, Other, Path, Replace);
      if Check /= Local.Ready then
         return Check;
      end if;
      return Write_Copy (Value, Source, Other, Path, Pages, Replace, List, Crops, Outline, Edited, Other_Crops,
                         8#600#);
   end Save;

   --  Each page's From_Canonical in Source as it is now, or False when it cannot be read.
   function Old_Spaces (Value : Viewer_State.Snapshot; Source : String; Into : out Viewer_Page_Moves.Spaces)
      return Local.Outcome
   is
      Input : aliased Viewer_Sources.File;
      Library : Pdflib.Contexts.Context;
      Doc : Pdflib.Documents.Document;
      Page : Pdflib.Pages.Page_Descriptor;
      Check : Local.Outcome;
      Result : Pdflib.Status := Pdflib.Success;
   begin
      Into := [others => Pdflib.Geometry.Identity];
      Viewer_Copies.Open (Source, Value.Digest, Input, Library, Doc, Check, Repair => Value.Repair);
      for I in Into'Range loop
         exit when Check /= Local.Ready or else I > Pdflib.Pages.Count (Doc);
         Pdflib.Pages.Get (Doc, I, Page, Result);
         Check := (if Result = Pdflib.Success then Local.Ready else Local.Failed);
         Into (I) := Page.From_Canonical;
      end loop;
      return Check;
   end Old_Spaces;

   --  The rewritten file's fingerprint and each of its pages' To_Canonical, or False when it cannot be read.
   function New_Spaces (Path : String; Digest : out Viewer_Sessions.Fingerprint; Into : out Viewer_Page_Moves.Spaces)
      return Boolean
   is
      Hex : constant String := "0123456789abcdef";
      Input : aliased Viewer_Sources.File;
      Library : Pdflib.Contexts.Context;
      Doc : Pdflib.Documents.Document;
      Page : Pdflib.Pages.Page_Descriptor;
      Hash : Pdflib.Documents.Source_Digest;
      Result : Pdflib.Status := Pdflib.IO_Error;
   begin
      Digest := [others => ' '];
      Into := [others => Pdflib.Geometry.Identity];
      Input.Acquire (Hostkit.Fs.Canonical_Path (Path), Result);
      if Result = Pdflib.Success then
         Library.Create (Result => Result);
      end if;
      if Result = Pdflib.Success then
         Doc.Open_Source (Input'Unchecked_Access, Library, Result, Repair => False);
      end if;
      if Result = Pdflib.Success then
         Doc.Fingerprint (Hash, Result);
      end if;
      if Result /= Pdflib.Success or else Pdflib.Pages.Count (Doc) /= Into'Length then
         return False;
      end if;
      for I in Hash'Range loop
         Digest (2 * I - 1 .. 2 * I) := Hex (1 + Natural (Hash (I)) / 16) & Hex (1 + Natural (Hash (I)) mod 16);
      end loop;
      for I in Into'Range loop
         Pdflib.Pages.Get (Doc, I, Page, Result);
         if Result /= Pdflib.Success then
            return False;
         end if;
         Into (I) := Page.To_Canonical;
      end loop;
      return True;
   end New_Spaces;

   function Save_In_Place
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source : String;
      Pages, Crops : Copies.Choice_Vectors.Vector; Outline : Viewer_Outline_Edits.Item_Vectors.Vector;
      Edited : Boolean) return Viewer_State.Outcome
   is
      Known : Boolean := False;
      Mode : Natural := 0;
      Check : Local.Outcome;
      Old_Out : Viewer_Page_Moves.Spaces (1 .. Positive'Max (1, Value.Pages));
      New_In : Viewer_Page_Moves.Spaces (1 .. Positive'Max (1, Natural (Pages.Length)));
      Digest : Viewer_Sessions.Fingerprint;
   begin
      if Value.Encrypted or else Pages.Is_Empty or else Hostkit.Fs.Is_Link (Source)
        or else Hostkit.Fs.Kind_Of (Source) /= Hostkit.Fs.Ordinary_File_Entry
      then
         return Local.Refused;
      end if;
      Mode := Hostkit.Metadata.File_Permission_Bits (Source, Known);
      if not Known then
         return Local.Refused;
      end if;
      Check := Old_Spaces (Value, Source, Old_Out);
      if Check = Local.Ready then
         Check := Write_Copy (Value, Source, "", Source, Pages, True, "", Crops, Outline, Edited,
                              Copies.Choice_Vectors.Empty_Vector, Mode);
      end if;
      --  The marks follow their pages into the new file's state; the caller forgets the old one. Should the new
      --  file not read back, the file is still rewritten and the marks go with the old state.
      if Check = Local.Ready and then New_Spaces (Source, Digest, New_In) then
         declare
            Saved : constant Local.Outcome :=
              Local.Save (Store, Viewer_Page_Moves.Moved (Value, Pages, Old_Out, New_In, Digest));
            pragma Unreferenced (Saved);
         begin
            null;
         end;
      end if;
      return Check;
   end Save_In_Place;

   function Parse_Parts (Text : String; Count : Positive; Parts : out Part_Vectors.Vector) return Boolean is
      From : Positive := Text'First;
      Pages : Copies.Choice_Vectors.Vector;
   begin
      Parts.Clear;
      loop
         declare
            Stop : constant Natural := Ada.Strings.Fixed.Index (Text (From .. Text'Last), "/");
            To : constant Natural := (if Stop = 0 then Text'Last else Stop - 1);
         begin
            if Natural (Parts.Length) >= Max_Parts or else not Parse (Text (From .. To), Count, Pages) then
               Parts.Clear;
               return False;
            end if;
            Parts.Append (Pages);
            exit when Stop = 0;
            From := Stop + 1;
         end;
      end loop;
      return True;
   end Parse_Parts;

   function Halves (Count : Positive) return String is
      function Digits_Of (N : Natural) return String is (Ada.Strings.Fixed.Trim (N'Image, Ada.Strings.Left));
      Half : constant Natural := (Count + 1) / 2;
   begin
      return (if Count = 1 then "1" elsif Count = 2 then "1 / 2"
              else "1-" & Digits_Of (Half) & " / " & Digits_Of (Half + 1) & "-" & Digits_Of (Count));
   end Halves;

   function Part_Path (Path : String; Index : Positive) return String is
      Dot : constant Natural := Ada.Strings.Fixed.Index (Path, ".", Ada.Strings.Backward);
      Number : constant String := Ada.Strings.Fixed.Trim (Index'Image, Ada.Strings.Left);
   begin
      return (if Dot = 0 then Path & "-" & Number else Path (Path'First .. Dot - 1) & "-" & Number
              & Path (Dot .. Path'Last));
   end Part_Path;

   function Split
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String;
      Parts : Part_Vectors.Vector; Replace : Boolean; Crops : Copies.Choice_Vectors.Vector)
      return Viewer_State.Outcome
   is
      Check : Local.Outcome := (if Parts.Is_Empty then Local.Refused else Local.Ready);
   begin
      --  Every path first, so that a taken name stops the split before anything is written.
      for I in 1 .. Parts.Last_Index loop
         exit when Check /= Local.Ready;
         Check := Target (Store, Source, "", Part_Path (Path, I), Replace);
      end loop;
      for I in 1 .. Parts.Last_Index loop
         exit when Check /= Local.Ready;
         Check := Write_Copy (Value, Source, "", Part_Path (Path, I), Parts (I), Replace, "", Crops,
                              Viewer_Outline_Edits.Item_Vectors.Empty_Vector, False,
                              Copies.Choice_Vectors.Empty_Vector, 8#600#);
      end loop;
      return Check;
   end Split;

   function Save_Protected
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String; Replace, Remove : Boolean)
      return Viewer_State.Outcome
   is
      --  What a permissions password leaves the user: printing, forms, annotations and reading aloud.
      Restricted : constant Pdflib.Security.Permissions :=
        (Modify | Copy | Assemble => False, others => True);
      Check : Local.Outcome := Target (Store, Source, "", Path, Replace);
      Lock : aliased Pdflib.Security.Protection;
      Opening, Owner : Viewer_Sessions.Secret;
      Has_Opening, Has_Owner : Boolean := False;

      --  The protection, while the passwords are lent.
      procedure With_Opening (User : String) is
         procedure With_Owner (Own : String) is
         begin
            if User /= "" or else Own /= "" then
               Pdflib.Security.Protect (Lock, User, Own, (if Own = "" then (others => True) else Restricted));
            end if;
         end With_Owner;
      begin
         if Has_Owner then
            Viewer_Sessions.Use_Text (Owner, With_Owner'Access);
         else
            With_Owner ("");
         end if;
      end With_Opening;
   begin
      if Check /= Local.Ready then
         return Check;
      end if;
      if not Remove then
         Viewer_Copies.New_Key.Take (Opening, Has_Opening);
         Viewer_Copies.New_Owner_Key.Take (Owner, Has_Owner);
         if Has_Opening then
            Viewer_Sessions.Use_Text (Opening, With_Opening'Access);
         else
            With_Opening ("");
         end if;
         if not Pdflib.Security.Is_Set (Lock) then
            Viewer_Sessions.Clear (Opening);
            Viewer_Sessions.Clear (Owner);
            return Local.Refused;
         end if;
      end if;
      Check := Write_Copy (Value, Source, "", Path, Copies.Choice_Vectors.Empty_Vector, Replace, "",
                           Copies.Choice_Vectors.Empty_Vector, Viewer_Outline_Edits.Item_Vectors.Empty_Vector, False,
                           Copies.Choice_Vectors.Empty_Vector, 8#600#, Need => Viewer_Copies.Protection,
                           Given => Lock'Access);
      --  Asked for the source's password, the new ones are kept for the write that follows.
      if Check = Local.Needs_Password and then Has_Opening then
         Viewer_Copies.New_Key.Hold (Opening);
      end if;
      if Check = Local.Needs_Password and then Has_Owner then
         Viewer_Copies.New_Owner_Key.Hold (Owner);
      end if;
      Viewer_Sessions.Clear (Opening);
      Viewer_Sessions.Clear (Owner);
      return Check;
   end Save_Protected;

   function Save_Stamped
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String; Stamp : Copies.Stamping;
      Replace : Boolean;
      Fonts : Viewer_Stamp_Text.Font_Lists.Vector := Viewer_Stamp_Text.Font_Lists.Empty_Vector)
      return Viewer_State.Outcome
   is
      Check : constant Local.Outcome := Target (Store, Source, "", Path, Replace);
   begin
      if Check /= Local.Ready then
         return Check;
      end if;
      return Write_Copy (Value, Source, "", Path, Copies.Choice_Vectors.Empty_Vector, Replace, "",
                         Copies.Choice_Vectors.Empty_Vector, Viewer_Outline_Edits.Item_Vectors.Empty_Vector, False,
                         Copies.Choice_Vectors.Empty_Vector, 8#600#, Need => Viewer_Copies.Modify,
                         Stamp => Viewer_Stamp_Text.Prepared (Stamp, Fonts));
   end Save_Stamped;

end Viewer_Page_Copies;
