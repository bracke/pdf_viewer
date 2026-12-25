separate (Viewer_State)
function Target
  (Store : Files.Owner; Source, Path, Extension : String; Replace : Boolean) return Outcome
is
   function Valid_Path return Boolean is
     (Path'Length in 1 .. 4096 and then (for all C of Path => C /= ASCII.NUL)
      and then Guikit.Utf8.Is_Valid (Path) and then not FS.Is_Link (Path)
      and then Dirs.Extension (Path) = Extension);
begin
   if Files.Folder (Store) = "" or else not Valid_Path then
      return Refused;
   end if;
   declare
      Private_Root : constant String := FS.Canonical_Path (Files.Folder (Store));
      Parent : constant String := FS.Canonical_Path (Dirs.Containing_Directory (Path));
      Original : constant Meta.Entry_Identity := Meta.Entry_Identity_Of (Source);
      Present : constant Boolean := not FS.Entry_Is_Absent (Path);
      function Alias_Of_State (Destination : Meta.Entry_Identity) return Boolean is
         Found : Boolean := False;
         Count : Natural := 0;
         procedure Compare (Item : Dirs.Directory_Entry_Type) is
         begin
            Count := Count + 1;
            if Count > 2048 then
               raise Bad;
            end if;
            Found := Found or else Meta.Entry_Identity_Of (Dirs.Full_Name (Item)) = Destination;
         end Compare;
      begin
         Dirs.Search (Private_Root, "*", [Dirs.Ordinary_File => True, others => False], Compare'Access);
         return Found;
      end Alias_Of_State;
      function Safe_Destination return Boolean is
      begin
         if Private_Root = "" or else Parent = "" or else not Original.Available
           or else Ada.Strings.Fixed.Index (Parent & "/", Private_Root & "/") = 1
         then
            return False;
         elsif not Present then
            return True;
         end if;
         declare
            Destination : constant Meta.Entry_Identity := Meta.Entry_Identity_Of (Path);
         begin
            return FS.Kind_Of (Path) = FS.Ordinary_File_Entry and then Destination.Available
              and then Destination /= Original and then not Alias_Of_State (Destination);
         end;
      end Safe_Destination;
   begin
      if not Safe_Destination then
         return Refused;
      elsif Present and then not Replace then
         return Exists;
      end if;
      return Ready;
   end;
exception
   when Bad | Files.File_Error | Dirs.Name_Error | Dirs.Use_Error | Ada.IO_Exceptions.Device_Error => return Failed;
end Target;
