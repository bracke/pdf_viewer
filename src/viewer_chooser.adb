with Ada.Characters.Handling;
with Ada.Containers.Generic_Sort;
with Ada.Directories;
with Guikit.Utf8;
with Hostkit.Fs;
with Hostkit.Path_Text;

package body Viewer_Chooser is
   use Ada.Strings.Unbounded;
   package D renames Ada.Directories;
   package Sorting is new Paths.Generic_Sorting;

   function First (Value : Listing; Rows : Positive) return Positive is
     (Integer'Max (1, Value.Selected - (Rows - 1)));

   function Is_Root (Folder : String) return Boolean is
      Length : constant Natural := Hostkit.Path_Text.Root_Length (Folder);
   begin
      --  Root_Length leaves out the separator that closes a share.
      return Length > 0
        and then (for all C of Folder (Folder'First + Length .. Folder'Last) =>
                    Hostkit.Path_Text.Is_Separator_In (Folder, C));
   end Is_Root;

   function Resolve (Value : Listing; Name : String) return String is
      Folder : constant String := To_String (Value.Folder);
   begin
      if Name = "../" then
         return (if Is_Root (Folder) then Folder else D.Containing_Directory (Folder));
      elsif Folder = "" or else Name = "" or else Hostkit.Path_Text.Root_Length (Name) > 0 then
         return Name;
      end if;
      --  Folder is Full_Name's, so joined with the host's own separator.
      return Folder & (if Hostkit.Path_Text.Is_Separator_In (Folder, Folder (Folder'Last)) then ""
                       else [1 => Hostkit.Fs.Separator]) & Name;
   end Resolve;

   use type Ada.Calendar.Time;

   procedure Sort (Value : in out Listing) is
      Chosen : constant String := (if Value.Selected in 1 .. Value.Names.Last_Index then Value.Names (Value.Selected)
                                   else "");
      function Ends_In_Slash (Name : String) return Boolean is (Name /= "" and then Name (Name'Last) = '/');
      function Group (I : Positive) return Natural is
        (if Value.Names (I) = "../" then 0 elsif Ends_In_Slash (Value.Names (I)) then 1 else 2);
      function Folded (I : Positive) return String is (Ada.Characters.Handling.To_Lower (Value.Names (I)));
      function By_Name (L, R : Positive) return Boolean is
        (Folded (L) < Folded (R) or else (Folded (L) = Folded (R) and then Value.Names (L) < Value.Names (R)));
      function Same (L, R : Positive) return Boolean is
        (case Value.Nav.Key is
            when By_Name => Value.Names (L) = Value.Names (R),
            when By_Size => Value.Facts (L).Size = Value.Facts (R).Size,
            when By_Modified => Value.Facts (L).Dated = Value.Facts (R).Dated
              and then (not Value.Facts (L).Dated or else Value.Facts (L).Modified = Value.Facts (R).Modified));
      function Up (Low, High : Positive) return Boolean is
        (case Value.Nav.Key is
            when By_Name => By_Name (Low, High),
            when By_Size => Value.Facts (Low).Size < Value.Facts (High).Size,
            when By_Modified => (not Value.Facts (Low).Dated and then Value.Facts (High).Dated)
              or else (Value.Facts (Low).Dated and then Value.Facts (High).Dated
                       and then Value.Facts (Low).Modified < Value.Facts (High).Modified));
      function Before (L, R : Positive) return Boolean is
        (if Group (L) /= Group (R) then Group (L) < Group (R)
         elsif Same (L, R) then By_Name (L, R)
         elsif Value.Nav.Ascending then Up (L, R) else Up (R, L));
      procedure Swap (L, R : Positive) is
      begin
         Value.Names.Swap (L, R);
         Value.Facts.Swap (L, R);
      end Swap;
      procedure Sorted is new Ada.Containers.Generic_Sort (Positive, Before, Swap);
   begin
      if Value.Names.Is_Empty then
         return;
      end if;
      Sorted (1, Value.Names.Last_Index);
      for I in 1 .. Value.Names.Last_Index loop
         if Value.Names (I) = Chosen then
            Value.Selected := I;
         end if;
      end loop;
   end Sort;

   procedure Sort_By (Value : in out Listing; Key : Sort_Key) is
   begin
      Value.Nav.Ascending := not (Value.Nav.Key = Key and then Value.Nav.Ascending);
      Value.Nav.Key := Key;
      Sort (Value);
   end Sort_By;

   procedure Visit (Value : in out Listing) is
   begin
      if Length (Value.Folder) > 0 then
         Value.Nav.Back.Append (To_String (Value.Folder));
      end if;
      Value.Nav.Forward.Clear;
   end Visit;

   procedure Step (Value : in out Listing; Ahead : Boolean; Path : out Unbounded_String) is
      procedure Move (From, To : in out Paths.Vector) is
      begin
         if not From.Is_Empty then
            Path := To_Unbounded_String (From.Last_Element);
            From.Delete_Last;
            To.Append (To_String (Value.Folder));
         end if;
      end Move;
   begin
      Path := Null_Unbounded_String;
      if Ahead then
         Move (Value.Nav.Forward, Value.Nav.Back);
      else
         Move (Value.Nav.Back, Value.Nav.Forward);
      end if;
   end Step;

   procedure Seek_Typed (Value : in out Listing) is
      Typed : constant String := Ada.Characters.Handling.To_Lower (To_String (Value.Nav.Typed));
   begin
      if Typed /= "" then
         for I in 1 .. Value.Names.Last_Index loop
            declare
               Name : constant String := Ada.Characters.Handling.To_Lower (Shown_Name (Value.Names (I)));
            begin
               if Name'Length >= Typed'Length and then Name (Name'First .. Name'First + Typed'Length - 1) = Typed
               then
                  Value.Selected := I;
                  return;
               end if;
            end;
         end loop;
      end if;
   end Seek_Typed;

   --  The size and time of an entry, as far as they can be read.
   function Fact_Of (Value : Listing; Name : String) return Fact is
      Inside : constant Boolean := Name (Name'Last) = '/';
      Full : constant String := Resolve (Value, (if Inside then Name (Name'First .. Name'Last - 1) else Name));
      Result : Fact;
   begin
      if not Inside then
         Result.Size := Long_Long_Integer (D.Size (Full));
      end if;
      Result.Modified := D.Modification_Time (Full);
      Result.Dated := True;
      return Result;
   exception
      when D.Name_Error | D.Use_Error | Constraint_Error =>  --  AQ: audited. What cannot be read stays unknown.
         return Result;
   end Fact_Of;

   --  Each entry's size and time, read after its name, and the entries sorted as the chooser sorts them.
   procedure Add_Facts (Value : in out Listing) is
   begin
      for Name of Value.Names loop
         Value.Facts.Append (if Name = "../" then (others => <>) else Fact_Of (Value, Name));
      end loop;
      Sort (Value);
   end Add_Facts;

   procedure Browse (Value : in out Listing; Path : String) is
      Search : D.Search_Type;
      Item : D.Directory_Entry_Type;
      Folders, Files : Paths.Vector;
      Count : Natural := 0;
      Started : Boolean := False;
      Kept : constant Navigation := Value.Nav;
      use type D.File_Kind;
   begin
      Value := (Nav => Kept, others => <>);
      Value.Folder := To_Unbounded_String (D.Full_Name (Path));
      D.Start_Search (Search, To_String (Value.Folder), "", [D.Directory | D.Ordinary_File => True, others => False]);
      Started := True;
      while D.More_Entries (Search) loop
         if Count = 2_048 then
            Value.Partial := True;
            exit;
         end if;
         D.Get_Next_Entry (Search, Item);
         Count := Count + 1;
         declare
            Name : constant String := D.Simple_Name (Item);
         begin
            if Name /= "" and then Name (Name'First) /= '.' and then Guikit.Utf8.Is_Valid (Name)
              and then (for all C of Name => C >= ' ' and then C /= ASCII.DEL)
              and then not Hostkit.Fs.Is_Link (D.Full_Name (Item))
            then
               if D.Kind (Item) = D.Directory then
                  Folders.Append (Name & "/");
               elsif Ada.Characters.Handling.To_Lower (D.Extension (Name)) = "pdf" then
                  Files.Append (Name);
               end if;
            end if;
         end;
      end loop;
      D.End_Search (Search);
      Started := False;
      Sorting.Sort (Folders);
      Sorting.Sort (Files);
      if not Is_Root (To_String (Value.Folder)) then
         Value.Names.Append ("../");
      end if;
      Value.Names.Append (Folders);
      Value.Names.Append (Files);
      Add_Facts (Value);
   exception
      when D.Name_Error | D.Use_Error | D.Device_Error =>
         if Started then
            D.End_Search (Search);
         end if;
         Value.Failed := True;
   end Browse;
end Viewer_Chooser;
