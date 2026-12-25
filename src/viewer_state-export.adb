separate (Viewer_State)
function Export
  (Store : Files.Owner; Value : Snapshot; Source, Path : String;
   Markdown, Replace, Copy_Allowed : Boolean) return Outcome
is
   function Valid_Path return Boolean is
     (Path'Length in 1 .. 4096 and then (for all C of Path => C /= ASCII.NUL)
      and then Guikit.Utf8.Is_Valid (Path) and then not FS.Is_Link (Path)
      and then Dirs.Extension (Path) = (if Markdown then "md" else "json"));

   function Escape (S : Unbounded_String) return String is
      R : Unbounded_String;
   begin
      for C of To_String (S) loop
         if C < ' ' or else C = ASCII.DEL then
            Append (R, ' ');
         else
            if C in '!' .. '/' | ':' .. '@' | '[' .. '`' | '{' .. '~' then
               Append (R, '\');
            end if;
            Append (R, C);
         end if;
      end loop;
      return To_String (R);
   end Escape;
   function Report return String is
      R : Unbounded_String := To_Unbounded_String ("# PDF Viewer" & ASCII.LF & ASCII.LF
        & "Schema 1  " & ASCII.LF & "PDF SHA-256 " & Value.Digest & ASCII.LF);
   begin
      for M of Value.Entries loop
         Append (R, ASCII.LF & "## " & M.Kind'Image & " / Page" & M.Page'Image & ASCII.LF
                 & Escape (M.Label) & ASCII.LF & M.Id & "  " & ASCII.LF & M.Modified & " UTC  " & ASCII.LF
                 & "Color" & M.Color'Image & "  " & ASCII.LF & "Anchor"
                 & M.Anchor.X'Image & M.Anchor.Y'Image & ASCII.LF & ASCII.LF
                 & Escape (M.Body_Text) & ASCII.LF & ASCII.LF & Escape (M.Quote) & ASCII.LF);
         for B of M.Boxes loop
            Append (R, ASCII.LF & "    Page" & B.Page'Image);
            for P of B.Box loop
               Append (R, " (" & P.X'Image & "," & P.Y'Image & ")");
            end loop;
         end loop;
         Append (R, ASCII.LF);
      end loop;
      return To_String (R);
   end Report;
begin
   if not Copy_Allowed or else not Valid (Value) or else Files.Folder (Store) = ""
     or else not Valid_Path
   then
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
      declare
         Data : constant String := (if Markdown then Report else Encode (Value));
      begin
         return (if Data'Length > Maximum then Refused
                 elsif Files.Write (Path, Data, Present and then Replace) then Ready else Failed);
      end;
   end;
exception
   when Bad | Files.File_Error | Dirs.Name_Error | Dirs.Use_Error | Ada.IO_Exceptions.Device_Error => return Failed;
end Export;
