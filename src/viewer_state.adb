with Ada.Calendar.Formatting;
with Ada.Directories;
with Ada.IO_Exceptions;
with Ada.Strings.Fixed;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Ada.Strings.Wide_Wide_Fixed;
with Ada.Wide_Wide_Characters.Handling;
with Guikit.Utf8;
with Hostkit.Durability;
with Hostkit.Fs;
with Hostkit.Metadata;
with Jsonlib.Documents; use Jsonlib.Documents;
with Jsonlib.Errors;
with Jsonlib.Parsers;
with Jsonlib.Serializers;
with Pdflib.Diagnostics;
package body Viewer_State is
   use Ada.Strings.Unbounded;
   package Files renames Viewer_Files;
   package FS renames Hostkit.Fs;
   package Meta renames Hostkit.Metadata;
   package Geo renames Pdflib.Geometry;
   package Dirs renames Ada.Directories;
   use type Meta.Entry_Identity, FS.Entry_Kind, Hostkit.Durability.Outcome;
   Maximum : constant := 4_194_304;
   Basis : constant String := "pdflib-canonical-v1";
   Bad : exception;
   function Initial (Info : Viewer_Sessions.Snapshot) return Snapshot is
     ((Digest => Info.Digest, Pages => Info.Pages, Repair => Info.Repair_Mode,
       Rebuilt => Info.Repairs (Pdflib.Diagnostics.Page_Tree_Rebuilt), Encrypted => Info.Security.Encrypted,
       others => <>));
   function Hex (S : String) return Boolean is (for all C of S => C in '0' .. '9' | 'a' .. 'f');
   function Valid (P : Geo.Point) return Boolean is (P.X in -1.0E10 .. 1.0E10 and then P.Y in -1.0E10 .. 1.0E10);
   function Valid_Date (Stamp : String) return Boolean is
      package Time_Format renames Ada.Calendar.Formatting;
   begin
      return Time_Format.Image (Ada.Calendar.Time'(Time_Format.Value (Stamp))) = Stamp;
   exception
      when Constraint_Error | Ada.Calendar.Time_Error => return False;
   end Valid_Date;

   function Valid_Text (M : Mark; Protected_File : Boolean) return Boolean is
     (Length (M.Label) <= 640 and then Length (M.Body_Text) <= 4096 and then Length (M.Quote) <= 512
      and then Guikit.Utf8.Is_Valid (To_String (M.Body_Text))
      and then Guikit.Utf8.Is_Valid (To_String (M.Quote))
      and then Guikit.Utf8.Is_Valid (To_String (M.Label))
      and then (not Protected_File or else (Length (M.Label) = 0 and then Length (M.Quote) = 0)));

   function Point_Count (M : Mark) return Natural is
      Total : Natural := 0;
   begin
      for S of M.Strokes loop
         Total := Total + Natural'Min (S.Last_Index, Most_Points + 1);
         exit when Total > Most_Points;
      end loop;
      return Total;
   end Point_Count;

   --  Corners at least a point apart in both directions.
   function Spread (S : Point_Lists.Vector) return Boolean is
     (S.Last_Index = 2 and then abs (S (1).X - S (2).X) >= 1.0 and then abs (S (1).Y - S (2).Y) >= 1.0);

   --  Line ends at least a point apart one way.
   function Apart (S : Point_Lists.Vector) return Boolean is
     (S.Last_Index = 2 and then abs (S (1).X - S (2).X) + abs (S (1).Y - S (2).Y) >= 1.0);

   --  Beyond ink's strokes of two points or more: a polygon has one stroke of three corners or more, a line or
   --  arrow one of two ends, and shapes, text boxes, stamps and pictures one of two corners; a stamp also has its
   --  text, a picture its path.
   function Valid_Shape (M : Mark) return Boolean is
     (case Drawing_Kind (M.Kind) is
         when Freehand_Kind => True,
         when Polygon => M.Strokes.Last_Index = 1 and then M.Strokes (1).Last_Index >= 3,
         when Line | Arrow => M.Strokes.Last_Index = 1 and then Apart (M.Strokes (1)),
         when Stamp => M.Strokes.Last_Index = 1 and then Spread (M.Strokes (1)) and then Length (M.Body_Text) > 0,
         when Picture => M.Strokes.Last_Index = 1 and then Spread (M.Strokes (1)) and then Length (M.Body_Text) > 0,
         when others => M.Strokes.Last_Index = 1 and then Spread (M.Strokes (1)))
     with Pre => M.Kind in Drawing_Kind;

   --  Ink has strokes of at least two points; shapes and text boxes one stroke of two corners, lines of two ends.
   function Valid_Drawing (M : Mark) return Boolean is
     (if M.Kind not in Drawing_Kind then M.Strokes.Is_Empty
      else M.Strokes.Last_Index in 1 .. Most_Strokes and then Point_Count (M) <= Most_Points
        and then (for all S of M.Strokes => S.Last_Index >= 2 and then (for all P of S => Valid (P)))
        and then Valid_Shape (M));

   --  Whether M, at Index, replies to one annotation at most, as a note, and to an earlier note of its page.
   function Valid_Reply (M : Mark; Value : Snapshot; Index : Positive) return Boolean is
     (if M.Reply_To = [1 .. 32 => ' '] then M.Kind = Note or else M.Reply_To_Annotation = 0
      else M.Kind = Note and then M.Reply_To_Annotation = 0
           and then (for some J in 1 .. Index - 1 => Value.Entries (J).Id = M.Reply_To
                     and then Value.Entries (J).Kind = Note and then Value.Entries (J).Page = M.Page));

   function Valid_Mark (M : Mark; Value : Snapshot; Index : Positive) return Boolean is
     (Hex (M.Id) and then M.Page <= Value.Pages and then Valid (M.Anchor)
      and then Valid_Text (M, Value.Encrypted) and then Valid_Drawing (M)
      and then (M.Kind /= Highlight or else not M.Boxes.Is_Empty)
      and then (for all J in 1 .. Index - 1 => M.Id /= Value.Entries (J).Id)
      and then Valid_Date (M.Created) and then Valid_Date (M.Modified) and then Valid_Reply (M, Value, Index)
      and then (Pdflib.Annotations."=" (M.State, Pdflib.Annotations.No_State) or else M.Reply_To /= [1 .. 32 => ' ']
                or else M.Reply_To_Annotation > 0)
      and then Pdflib.Annotations."/=" (M.Icon, Pdflib.Annotations.Other_Icon));

   function Valid_Field (F : Field_Value) return Boolean is
     (Length (F.Name) in 1 .. Longest_Field and then Length (F.Value) <= Longest_Field
      and then Guikit.Utf8.Is_Valid (To_String (F.Name)) and then Guikit.Utf8.Is_Valid (To_String (F.Value)));

   function Valid_Fields (Value : Snapshot) return Boolean is
     (Value.Fields.Last_Index <= Most_Fields
      and then (for all I in 1 .. Value.Fields.Last_Index => Valid_Field (Value.Fields (I))
                and then (for all J in 1 .. I - 1 => Value.Fields (J).Name /= Value.Fields (I).Name)));

   function Put_Field (Value : in out Snapshot; Name, Entered : String) return Boolean is
      Item : constant Field_Value := (To_Unbounded_String (Name), To_Unbounded_String (Entered));
   begin
      if not Valid_Field (Item) then
         return False;
      end if;
      for F of Value.Fields loop
         if F.Name = Item.Name then
            if F.Value /= Item.Value then
               F.Value := Item.Value;
               Value.Revision := Value.Revision + 1;
            end if;
            return True;
         end if;
      end loop;
      if Value.Fields.Last_Index >= Most_Fields then
         return False;
      end if;
      Value.Fields.Append (Item);
      Value.Revision := Value.Revision + 1;
      return True;
   end Put_Field;

   function Valid_Change (C : Annotation_Change) return Boolean is
     ((C.Removed or else C.Retexted or else C.Moved or else C.Recoloured or else C.Retargeted)
      and then Length (C.Body_Text) <= Longest_Field
      and then (not C.Retargeted
                or else (if C.Target_Page = 0 then Length (C.URI) in 1 .. 2048
                           and then (for all Ch of To_String (C.URI) => Ch in '!' .. '~')
                         else Length (C.URI) = 0))
      and then Guikit.Utf8.Is_Valid (To_String (C.Body_Text))
      and then Valid (C.Bounds.Lower_Left) and then Valid (C.Bounds.Upper_Right)
      and then (not C.Moved
                or else (Valid (C.Frame.Lower_Left) and then Valid (C.Frame.Upper_Right)
                         and then C.Frame.Upper_Right.X - C.Frame.Lower_Left.X >= 1.0
                         and then C.Frame.Upper_Right.Y - C.Frame.Lower_Left.Y >= 1.0)));

   function Valid_Changes (Value : Snapshot) return Boolean is
     (Value.Changes.Last_Index <= Most_Changes
      and then (for all I in 1 .. Value.Changes.Last_Index =>
                  Valid_Change (Value.Changes (I)) and then Value.Changes (I).Page <= Value.Pages
                  and then (for all J in 1 .. I - 1 =>
                              Value.Changes (J).Page /= Value.Changes (I).Page
                              or else Value.Changes (J).Position /= Value.Changes (I).Position)));

   function Valid_Crops (Value : Snapshot; Crops : Page_Crops.Vector) return Boolean is
     (Crops.Last_Index <= Most_Crops
      and then (for all I in 1 .. Crops.Last_Index =>
                  Crops (I).First <= Crops (I).Last and then Crops (I).Last <= Value.Pages
                  and then (I = 1 or else Crops (I).First > Crops (I - 1).Last)
                  and then Valid (Crops (I).Box.Lower_Left) and then Valid (Crops (I).Box.Upper_Right)
                  and then Crops (I).Box.Upper_Right.X - Crops (I).Box.Lower_Left.X >= 1.0
                  and then Crops (I).Box.Upper_Right.Y - Crops (I).Box.Lower_Left.Y >= 1.0));

   function Put_Crops (Value : in out Snapshot; Crops : Page_Crops.Vector) return Boolean is
   begin
      if not Valid_Crops (Value, Crops) then
         return False;
      elsif Page_Crops."/=" (Value.Crops, Crops) then
         Value.Crops := Crops;
         Value.Revision := Value.Revision + 1;
      end if;
      return True;
   end Put_Crops;

   function Change_Index (Value : Snapshot; Page, Position : Positive) return Natural is
   begin
      for I in 1 .. Value.Changes.Last_Index loop
         if Value.Changes (I).Page = Page and then Value.Changes (I).Position = Position then
            return I;
         end if;
      end loop;
      return 0;
   end Change_Index;

   procedure Remember (Value : in out Snapshot; Before : Marks.Vector);

   function Put_Change (Value : in out Snapshot; Item : Annotation_Change) return Boolean is
      Index : constant Natural := Change_Index (Value, Item.Page, Item.Position);
   begin
      if not (Item.Removed or else Item.Retexted or else Item.Moved or else Item.Recoloured or else Item.Retargeted)
      then
         if Index > 0 then
            Remember (Value, Value.Entries);
            Value.Changes.Delete (Index);
            Value.Revision := Value.Revision + 1;
         end if;
         return True;
      elsif not Valid_Change (Item) or else Item.Page > Value.Pages
        or else (Index = 0 and then Value.Changes.Last_Index >= Most_Changes)
      then
         return False;
      elsif Index > 0 and then Value.Changes (Index) = Item then
         return True;
      end if;
      Remember (Value, Value.Entries);
      if Index = 0 then
         Value.Changes.Append (Item);
      else
         Value.Changes.Replace_Element (Index, Item);
      end if;
      Value.Revision := Value.Revision + 1;
      return True;
   end Put_Change;

   function Valid (Value : Snapshot) return Boolean is
      Count : Natural := 0;
   begin
      if not Hex (Value.Digest) or else Value.Pages not in 1 .. 50_000 or else Value.Place.Page > Value.Pages
        or else not Valid (Value.Place.Anchor) or else Value.Entries.Last_Index > 256 or else not Valid_Fields (Value)
        or else not Valid_Changes (Value) or else not Valid_Crops (Value, Value.Crops)
      then
         return False;
      end if;
      for I in 1 .. Value.Entries.Last_Index loop
         declare
            M : Mark renames Value.Entries (I);
         begin
            if not Valid_Mark (M, Value, I) then
               return False;
            end if;
            Count := Count + M.Boxes.Last_Index;
            if Count > 8192 then
               return False;
            end if;
            for B of M.Boxes loop
               if B.Page > Value.Pages or else (for some P of B.Box => not Valid (P)) then
                  return False;
               end if;
            end loop;
         end;
      end loop;
      return True;
   end Valid;
   --  Keep Before for undo, dropping the oldest past Most_Undo, and end what can be redone.
   procedure Remember (Value : in out Snapshot; Before : Marks.Vector) is
   begin
      if Value.Undo.Last_Index = Most_Undo then
         Value.Undo.Delete_First;
      end if;
      Value.Undo.Append (History_Step'(Before, Value.Changes));
      Value.Redo.Clear;
   end Remember;

   --  Where a new mark goes: at the end, or for a reply right after its note's thread: that note and the replies
   --  right after it that answer it or one of them.
   function Place_Of (Value : Snapshot; Item : Mark) return Positive is
      Last : Natural := 0;
   begin
      if Item.Reply_To = [1 .. 32 => ' '] then
         return Value.Entries.Last_Index + 1;
      end if;
      for I in 1 .. Value.Entries.Last_Index loop
         if Value.Entries (I).Id = Item.Reply_To then
            Last := I;
         end if;
      end loop;
      if Last = 0 then
         return Value.Entries.Last_Index + 1;
      end if;
      declare
         First : constant Positive := Last;
      begin
         while Last < Value.Entries.Last_Index
           and then (for some J in First .. Last => Value.Entries (Last + 1).Reply_To = Value.Entries (J).Id)
         loop
            Last := Last + 1;
         end loop;
      end;
      return Last + 1;
   end Place_Of;

   function Put (Value : in out Snapshot; Item : Mark; Index : Natural := 0) return Boolean is
      M : Mark := Item;
      Old : Mark;
      --  Where a new mark was put.
      Where : Positive := 1;
      Before : constant Marks.Vector := Value.Entries;
   begin
      if Index > Value.Entries.Last_Index or else (Index = 0 and then Value.Entries.Last_Index = 256) then
         return False;
      end if;
      M.Modified := Ada.Calendar.Formatting.Image (Ada.Calendar.Clock);
      if Value.Encrypted then
         M.Quote := Null_Unbounded_String;
         M.Label := Null_Unbounded_String;
      end if;
      if Index = 0 then
         M.Created := M.Modified;
         M.Id := Files.Random_ID;
         Where := Place_Of (Value, M);
         Value.Entries.Insert (Where, M);
      else
         Old := Value.Entries (Index);
         M.Id := Old.Id;
         M.Created := Old.Created;
         Value.Entries.Replace_Element (Index, M);
      end if;
      if not Valid (Value) then
         if Index = 0 then
            Value.Entries.Delete (Where);
         else
            Value.Entries.Replace_Element (Index, Old);
         end if;
         return False;
      end if;
      Remember (Value, Before);
      Value.Revision := Value.Revision + 1;
      return True;
   end Put;
   function Put_All (Value : in out Snapshot; Items : Marks.Vector) return Natural is
      Before : constant Marks.Vector := Value.Entries;
      Now : constant String := Ada.Calendar.Formatting.Image (Ada.Calendar.Clock);
      Added : Natural := 0;
   begin
      for Item of Items loop
         exit when Value.Entries.Last_Index = 256;
         declare
            M : Mark := Item;
         begin
            M.Modified := Now;
            M.Created := Now;
            M.Id := Files.Random_ID;
            if Value.Encrypted then
               M.Quote := Null_Unbounded_String;
               M.Label := Null_Unbounded_String;
            end if;
            Value.Entries.Append (M);
            if Valid_Mark (M, Value, Value.Entries.Last_Index) then
               Added := Added + 1;
            else
               Value.Entries.Delete_Last;
            end if;
         end;
      end loop;
      if Added > 0 then
         Remember (Value, Before);
         Value.Revision := Value.Revision + 1;
      end if;
      return Added;
   end Put_All;
   procedure Remove (Value : in out Snapshot; Index : Positive) is
      --  The marks removed so far.
      Gone : Marks.Vector;
      --  Whether the mark at I answers one of them.
      function Answers_Gone (I : Positive) return Boolean is
        (Value.Entries (I).Reply_To /= [1 .. 32 => ' ']
         and then (for some G of Gone => G.Id = Value.Entries (I).Reply_To));
      Next : Positive := Index;
   begin
      if Index <= Value.Entries.Last_Index then
         Remember (Value, Value.Entries);
         --  The mark, then every reply to it or to a reply removed before it.
         Gone.Append (Value.Entries (Index));
         Value.Entries.Delete (Index);
         while Next <= Value.Entries.Last_Index loop
            if Answers_Gone (Next) then
               Gone.Append (Value.Entries (Next));
               Value.Entries.Delete (Next);
            else
               Next := Next + 1;
            end if;
         end loop;
         Value.Revision := Value.Revision + 1;
      end if;
   end Remove;
   procedure Clear_Marks (Value : in out Snapshot) is
   begin
      if not Value.Entries.Is_Empty then
         Remember (Value, Value.Entries);
         Value.Entries.Clear;
         Value.Revision := Value.Revision + 1;
      end if;
   end Clear_Marks;
   --  Move the newest list of From into Value's marks, keeping the current marks in To.
   function Swap (Value : in out Snapshot; From, To : in out Mark_History.Vector) return Boolean is
   begin
      if From.Is_Empty then
         return False;
      end if;
      To.Append (History_Step'(Value.Entries, Value.Changes));
      Value.Entries := From.Last_Element.Entries;
      Value.Changes := From.Last_Element.Changes;
      From.Delete_Last;
      Value.Revision := Value.Revision + 1;
      return True;
   end Swap;
   function Undo (Value : in out Snapshot) return Boolean is
      Back : Mark_History.Vector := Value.Undo;
      Again : Mark_History.Vector := Value.Redo;
   begin
      return Done : constant Boolean := Swap (Value, Back, Again) do
         Value.Undo := Back;
         Value.Redo := Again;
      end return;
   end Undo;
   function Redo (Value : in out Snapshot) return Boolean is
      Back : Mark_History.Vector := Value.Undo;
      Again : Mark_History.Vector := Value.Redo;
   begin
      return Done : constant Boolean := Swap (Value, Again, Back) do
         Value.Undo := Back;
         Value.Redo := Again;
      end return;
   end Redo;
   procedure Forget_History (Value : in out Snapshot) is
   begin
      Value.Undo.Clear;
      Value.Redo.Clear;
   end Forget_History;
   function Matches
     (Item : Mark; Filter : String; Described : access function (Item : Mark) return String := null) return Boolean
   is
      package W renames Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
      --  Text in lower case, or empty when it is not UTF-8.
      function Folded (Text : String) return Wide_Wide_String is
      begin
         return Ada.Wide_Wide_Characters.Handling.To_Lower (W.Decode (Text));
      exception
         when Ada.Strings.UTF_Encoding.Encoding_Error =>  --  AQ: audited exception boundary. Not UTF-8: no match.
            return "";
      end Folded;
      Wanted : constant Wide_Wide_String := Folded (Filter);
      function Holds (Text : Unbounded_String) return Boolean is
        (Ada.Strings.Wide_Wide_Fixed.Index (Folded (To_String (Text)), Wanted) > 0);
   begin
      return Filter'Length = 0
        or else (Wanted'Length > 0
                 and then (Holds (Item.Body_Text) or else Holds (Item.Label) or else Holds (Item.Quote)
                           or else (Described /= null and then Holds (To_Unbounded_String (Described (Item))))));
   end Matches;

   function Listed_Count
     (Entries : Marks.Vector; Filter : String; Described : access function (Item : Mark) return String := null)
      return Natural is
     ([for M of Entries => (if Matches (M, Filter, Described) then 1 else 0)]'Reduce ("+", 0));

   function Listed
     (Entries : Marks.Vector; Filter : String; Position : Positive;
      Described : access function (Item : Mark) return String := null; Order : Mark_Order := As_Kept)
      return Positive
   is
      No_Reply : constant String (1 .. 32) := [others => ' '];
      No_Date : constant String (1 .. 19) := [others => ' '];
      Shown : array (1 .. Entries.Last_Index) of Natural := [others => 0];
      Count : Natural := 0;
      --  The note a reply's thread starts with: replies are kept after the note they answer.
      function Head (I : Positive) return Positive is
         J : Positive := I;
      begin
         while J > 1 and then Entries (J).Reply_To /= No_Reply loop
            J := J - 1;
         end loop;
         return J;
      end Head;
      --  Whether the thread starting at A goes before the one starting at B.
      function Before (A, B : Positive) return Boolean is
        (case Order is
            when By_Page => Entries (A).Page < Entries (B).Page,
            when By_Date => Entries (A).Modified /= No_Date
                            and then (Entries (B).Modified = No_Date
                                      or else Entries (A).Modified > Entries (B).Modified),
            when By_Kind => Mark_Kind'Pos (Entries (A).Kind) < Mark_Kind'Pos (Entries (B).Kind),
            when As_Kept => False);
   begin
      for I in 1 .. Entries.Last_Index loop
         if Matches (Entries (I), Filter, Described) then
            --  A stable insertion: after every mark whose thread does not go after this one's.
            declare
               Place : Natural := Count;
            begin
               while Place > 0 and then Before (Head (I), Head (Shown (Place))) loop
                  Shown (Place + 1) := Shown (Place);
                  Place := Place - 1;
               end loop;
               Shown (Place + 1) := I;
               Count := Count + 1;
            end;
         end if;
      end loop;
      if Position > Count then
         raise Program_Error;
      end if;
      return Shown (Position);
   end Listed;

   procedure Acknowledge (Value : in out Snapshot; Revision : Natural) is
   begin
      if Revision in Value.Saved .. Value.Revision then
         Value.Saved := Revision;
      end if;
   end Acknowledge;
   function Encode (Value : Snapshot) return String is separate;
   function Decode (Data : String; Value : in out Snapshot) return Outcome is separate;
   function Name (Store : Files.Owner; Value : Snapshot) return String is
   begin
      if Files.Folder (Store) = "" or else not Hex (Value.Digest) then
         raise Bad;
      end if;
      return Files.Folder (Store) & Value.Digest & ".json";
   end Name;
   function Restore (Path : String; Value : in out Snapshot) return Outcome is
   begin
      if FS.Entry_Is_Absent (Path) then
         return Missing;
      elsif FS.Is_Link (Path) then
         return Refused;
      end if;
      return Decode (To_String (Files.Read (Path, Maximum)), Value);
   exception
      when Files.File_Error => return Failed;
   end Restore;
   function Load (Store : Files.Owner; Value : in out Snapshot) return Outcome is
   begin
      declare
         Path : constant String := Name (Store, Value);
         Code : constant Outcome := Restore (Path, Value);
         Backup : Outcome;
      begin
         if Code in Missing | Damaged then
            Backup := Restore (Path & ".bak", Value);
            if Backup = Ready then
               if Files.Writable (Store) and then not Files.Write (Path, Encode (Value), True) then
                  return Failed;
               end if;
               return Recovered;
            elsif Backup /= Missing then
               return Backup;
            end if;
         end if;
         return Code;
      end;
   exception
      when Bad | Files.File_Error | Dirs.Name_Error | Dirs.Use_Error | Ada.IO_Exceptions.Device_Error => return Failed;
   end Load;
   function Room (Store : Files.Owner; Path : String; Bytes : Natural) return Boolean is
      use type Dirs.File_Size;
      Total : Dirs.File_Size := Dirs.File_Size (Bytes);
      Count : Natural := 0;
      procedure Measure (Entry_Info : Dirs.Directory_Entry_Type) is
         P : constant String := Dirs.Full_Name (Entry_Info);
      begin
         Count := Count + 1;
         if Count > 2048 or else FS.Is_Link (P) then
            raise Bad;
         elsif Dirs.Simple_Name (Entry_Info) /= Dirs.Simple_Name (Path) & ".bak" then
            Total := Total + Dirs.Size (Entry_Info);
         end if;
      end Measure;
   begin
      Dirs.Search (Files.Folder (Store), "*", [Dirs.Ordinary_File => True, others => False], Measure'Access);
      return Total <= 128 * 1024 * 1024;
   end Room;
   function Save (Store : Files.Owner; Value : Snapshot) return Outcome is
      Old : Snapshot := Value;
      Code : Outcome;
      function Missing_Base (Path : String) return Boolean is
        (Value.Saved /= 0 or else not FS.Entry_Is_Absent (Path & ".bak"));
      function Already_Committed (Data : String) return Boolean is
        (Old.Revision = Value.Revision and then Encode (Old) = Data);
   begin
      if not Files.Writable (Store) then
         return Read_Only;
      elsif not Valid (Value) then
         return Refused;
      end if;
      declare
         Path : constant String := Name (Store, Value);
         Data : constant String := Encode (Value);
      begin
         if Data'Length > Maximum or else not Room (Store, Path, Data'Length) then
            return Refused;
         end if;
         Code := Restore (Path, Old);
         if Code not in Ready | Missing then
            return Code;
         elsif Code = Ready and then Old.Revision /= Value.Saved then
            return (if Already_Committed (Data) then Ready else Conflict);
         elsif Code = Missing and then Missing_Base (Path) then
            return Conflict;
         elsif Code = Ready and then not Files.Write (Path & ".bak", Encode (Old), True) then
            return Failed;
         end if;
         return (if Files.Write (Path, Data, Code = Ready) then Ready else Failed);
      end;
   exception
      when Bad | Files.File_Error | Dirs.Name_Error | Dirs.Use_Error | Ada.IO_Exceptions.Device_Error => return Failed;
   end Save;
   function Delete (Store : Files.Owner; Value : Snapshot) return Outcome is
   begin
      if not Files.Writable (Store) then
         return Read_Only;
      end if;
      declare
         Path : constant String := Name (Store, Value);
         function Clear (P : String) return Boolean is
           (FS.Entry_Is_Absent (P) or else (not FS.Is_Link (P) and then FS.Delete_File (P)));
      begin
         return (if Clear (Path & ".bak") and then Clear (Path)
                 and then Hostkit.Durability.Sync_Directory (Files.Folder (Store)) /= Hostkit.Durability.Failed
                 then Ready else Failed);
      end;
   exception
      when Bad | Files.File_Error | Dirs.Name_Error | Dirs.Use_Error | Ada.IO_Exceptions.Device_Error => return Failed;
   end Delete;
   function Export
     (Store : Files.Owner; Value : Snapshot; Source, Path : String;
      Markdown, Replace, Copy_Allowed : Boolean) return Outcome is separate;
   function Target
     (Store : Files.Owner; Source, Path, Extension : String; Replace : Boolean) return Outcome is separate;
end Viewer_State;
