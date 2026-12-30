with Viewer_Stamp_Text;
with Ada.Directories;
with Ada.Strings.Unbounded;
with Hostkit.Fs;
with Pdflib.Contexts;
with Pdflib.Documents;
with Viewer_Copies;
with Viewer_Sessions;
with Viewer_Sources;

package body Viewer_Signing is

   package Local renames Viewer_State;
   package Copies renames Pdflib.Annotation_Copies;
   use Ada.Strings.Unbounded;
   use type Pdflib.Status;
   use type Local.Outcome;
   use type Hostkit.Fs.Entry_Kind;
   use type Ada.Directories.File_Size;

   --  Overwrites Item's characters before it is let go.
   procedure Scrub (Item : in out Unbounded_String) is
   begin
      for I in 1 .. Length (Item) loop
         Replace_Element (Item, I, ASCII.NUL);
      end loop;
      Item := Null_Unbounded_String;
   end Scrub;

   --  The key file's bytes, or "" when it is too large or cannot be read; a larger file is never read at all.
   function Key_Bytes (Key_File : String) return Unbounded_String is
   begin
      if Hostkit.Fs.Size_Of (Key_File) > Largest_Key_File then
         return Null_Unbounded_String;
      end if;
      return Viewer_Files.Read (Key_File, Largest_Key_File);
   exception
      --  AQ: audited exception boundary. An unreadable key file is refused, as any unusable one is.
      when Viewer_Files.File_Error | Ada.Directories.Name_Error | Ada.Directories.Use_Error =>
         return Null_Unbounded_String;
   end Key_Bytes;

   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Key_File, Path : String;
      Replace : Boolean; Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector) return Viewer_State.Outcome
   is
      Check : Local.Outcome;
      Password : Viewer_Sessions.Secret;
      Opening : aliased Viewer_Sessions.Secret;
      Found, Held : Boolean;

      --  Whether Opening opens the encrypted document; it is wiped when it does not.
      function Opens return Local.Outcome is
         Input   : aliased Viewer_Sources.File;
         Library : Pdflib.Contexts.Context;
         Doc     : Pdflib.Documents.Document;
         Result  : Local.Outcome;
      begin
         Viewer_Copies.Open (Source, Value.Digest, Input, Library, Doc, Result, Repair => Value.Repair,
                             Unlock => True, Key => Opening'Access);
         if Result /= Local.Ready then
            Viewer_Sessions.Clear (Opening);
         end if;
         return Result;
      end Opens;
   begin
      if Key_File'Length = 0 or else Hostkit.Fs.Is_Link (Key_File)
        or else Hostkit.Fs.Kind_Of (Key_File) /= Hostkit.Fs.Ordinary_File_Entry
      then
         Viewer_Copies.Save_Key.Drop;
         Viewer_Copies.Document_Key.Drop;
         return Local.Refused;
      end if;
      Check := Local.Target (Store, Source, Path, "pdf", Replace);
      if Check /= Local.Ready then
         return Check;
      end if;
      --  An encrypted document's password is asked for first and the key bundle's then, so the document's is
      --  held again once it is known to open the document.
      Viewer_Copies.Document_Key.Take (Opening, Held);
      Viewer_Copies.Save_Key.Take (Password, Found);
      if not Found then
         if Value.Encrypted then
            Check := Opens;
            if Check /= Local.Ready then
               return Check;
            end if;
            Viewer_Copies.Document_Key.Hold (Opening);
         end if;
         return Local.Needs_Password;
      end if;
      declare
         Input   : aliased Viewer_Sources.File;
         Library : Pdflib.Contexts.Context;
         Doc     : Pdflib.Documents.Document;
         Written : Pdflib.Status := Pdflib.Success;
         Bundle  : Unbounded_String := Key_Bytes (Key_File);
         Wrote   : Boolean := False;

         --  The signed copy, while the password is lent.
         procedure Sign (Text : String) is
            Request : Copies.Signature_Request := (Bundle => Bundle, Password => To_Unbounded_String (Text),
                                                   others => <>);

            procedure Fill (Put : not null access procedure (Data : String); Ok : out Boolean) is
               procedure Emit (Data : Pdflib.Byte_Array) is
                  Part : String (1 .. Data'Length);
               begin
                  for I in Part'Range loop
                     Part (I) := Character'Val (Data (Data'First + I - 1));
                  end loop;
                  Put (Part);
               end Emit;
            begin
               Copies.Write (Doc, Viewer_Copies.Markups (Value), Fills, Viewer_Copies.Edits (Value), Request,
                             Emit'Access, Written,
                             Font => Viewer_Stamp_Text.Appearance
                                       (Viewer_Copies.Markups (Value), Fills, Viewer_Stamp_Text.Default_Fonts));
               Ok := Written = Pdflib.Success;
            end Fill;
         begin
            Wrote := Viewer_Files.Write_Parts (Path, not Hostkit.Fs.Entry_Is_Absent (Path), Fill'Access);
            Scrub (Request.Password);
            Scrub (Request.Bundle);
         exception
            when others =>  --  AQ: audited exception boundary. Wipe the password and key before the error goes on.
               Scrub (Request.Password);
               Scrub (Request.Bundle);
               raise;
         end Sign;
      begin
         if Length (Bundle) = 0 then
            Viewer_Sessions.Clear (Password);
            Viewer_Sessions.Clear (Opening);
            return Local.Refused;
         end if;
         Viewer_Copies.Open (Source, Value.Digest, Input, Library, Doc, Check, Repair => Value.Repair,
                             Unlock => Value.Encrypted, Key => Opening'Access);
         Viewer_Sessions.Clear (Opening);
         if Check = Local.Ready and then not Viewer_Copies.May (Doc, Viewer_Copies.Fill_Forms) then
            Check := Local.Refused;
         end if;
         if Check = Local.Ready then
            Viewer_Sessions.Use_Text (Password, Sign'Access);
         end if;
         Viewer_Sessions.Clear (Password);
         Scrub (Bundle);
         if Check /= Local.Ready then
            return Check;
         elsif Wrote then
            return Local.Ready;
         end if;
         return (if Written in Pdflib.Unsupported_Feature | Pdflib.Invalid_Argument then Local.Refused
                 else Local.Failed);
      exception
         when others =>  --  AQ: audited exception boundary. Wipe the password and key before the error goes on.
            Viewer_Sessions.Clear (Password);
            Viewer_Sessions.Clear (Opening);
            Scrub (Bundle);
            raise;
      end;
   end Save;

end Viewer_Signing;
