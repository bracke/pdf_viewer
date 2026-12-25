separate (Viewer_State)
function Export
  (Store : Files.Owner; Value : Snapshot; Source, Path : String;
   Markdown, Replace, Copy_Allowed : Boolean) return Outcome
is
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
   if not Copy_Allowed or else not Valid (Value) then
      return Refused;
   end if;
   declare
      Check : constant Outcome := Target (Store, Source, Path, (if Markdown then "md" else "json"), Replace);
      Present : constant Boolean := not FS.Entry_Is_Absent (Path);
   begin
      if Check /= Ready then
         return Check;
      end if;
      declare
         Data : constant String := (if Markdown then Report else Encode (Value));
      begin
         return (if Data'Length > Maximum then Refused
                 elsif Files.Write (Path, Data, Present and then Replace) then Ready else Failed);
      end;
   end;
exception
   when Files.File_Error | Dirs.Name_Error | Dirs.Use_Error | Ada.IO_Exceptions.Device_Error => return Failed;
end Export;
