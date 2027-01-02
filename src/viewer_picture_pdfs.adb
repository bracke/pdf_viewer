with Ada.Characters.Handling;
with Ada.Containers.Generic_Array_Sort;
with Ada.Containers.Indefinite_Vectors;
with Ada.Directories;
with Hostkit.Fs;
with Viewer_State;

package body Viewer_Picture_PDFs is

   use Ada.Strings.Unbounded;
   use type Ada.Directories.File_Kind, Pdflib.Status;
   package D renames Ada.Directories;
   package P renames Pdflib.Picture_Documents;
   package Path_Vectors is new Ada.Containers.Indefinite_Vectors (Positive, String);

   function Is_Picture (Name : String) return Boolean is
      Extension : constant String :=
        Ada.Characters.Handling.To_Lower (D.Extension (Name));
   begin
      return Extension in "png" | "jpg" | "jpeg" | "gif" | "bmp" | "tif" | "tiff" | "webp" | "svg" | "ico" | "tga"
        | "pnm" | "ppm" | "pgm" | "pbm" | "qoi" | "avif" | "heic";
   end Is_Picture;

   --  The pictures a path names: a folder's, in order of their names, or the one picture; at most one more than a
   --  document takes.
   function Listed (Pictures : String) return Path_Vectors.Vector is
      Found : Path_Vectors.Vector;
      procedure Take (Item : D.Directory_Entry_Type) is
      begin
         if Natural (Found.Length) <= P.Max_Pictures and then Is_Picture (D.Simple_Name (Item)) then
            Found.Append (D.Full_Name (Item));
         end if;
      end Take;
   begin
      if Pictures = "" or else not D.Exists (Pictures) then
         return Found;
      elsif D.Kind (Pictures) = D.Directory then
         D.Search (Pictures, "*", [D.Ordinary_File => True, others => False], Take'Access);
         declare
            type Name_Array is array (Positive range <>) of Unbounded_String;
            procedure Sort is new Ada.Containers.Generic_Array_Sort (Positive, Unbounded_String, Name_Array);
            Names : Name_Array (1 .. Natural (Found.Length));
         begin
            for I in Names'Range loop
               Names (I) := To_Unbounded_String (Found (I));
            end loop;
            Sort (Names);
            Found.Clear;
            for Name of Names loop
               Found.Append (To_String (Name));
            end loop;
         end;
      elsif D.Kind (Pictures) = D.Ordinary_File and then Is_Picture (Pictures) then
         Found.Append (D.Full_Name (Pictures));
      end if;
      return Found;
   end Listed;

   function Make
     (Store : Viewer_Files.Owner; Pictures, Path : String; Replace : Boolean; Size : Pdflib.Picture_Documents.Paper;
      Count : out Natural; Failed_Name : out Ada.Strings.Unbounded.Unbounded_String) return Outcome
   is
      Found : constant Path_Vectors.Vector := Listed (Pictures);
      Bytes : Unbounded_String;
      Result : Pdflib.Status;
      Reading : Natural := 0;

      procedure Read (Index : Positive; Data : out Unbounded_String) is
         Name : constant String := Found (Index);
      begin
         Reading := Index;
         if D.Size (Name) in 1 .. Largest_Picture then
            Data := Viewer_Files.Read (Name, Largest_Picture);
         else
            Data := Null_Unbounded_String;
         end if;
      exception
         when D.Name_Error | D.Use_Error =>  --  AQ: a picture gone or unreadable is refused by pdflib as empty.
            Data := Null_Unbounded_String;
      end Read;

      procedure Emit (Data : Pdflib.Byte_Array) is
         Text : String (1 .. Data'Length);
      begin
         for I in Data'Range loop
            Text (I - Data'First + 1) := Character'Val (Data (I));
         end loop;
         Append (Bytes, Text);
      end Emit;

      procedure Fill (Put : not null access procedure (Data : String); Ok : out Boolean) is
      begin
         Put (To_String (Bytes));
         Ok := True;
      end Fill;
   begin
      Count := Natural (Found.Length);
      Failed_Name := Null_Unbounded_String;
      if Found.Is_Empty then
         return No_Pictures;
      elsif Count > P.Max_Pictures then
         return Too_Many;
      end if;
      declare
         --  The first picture stands for the source, so the PDF replaces no picture.
         Check : constant Viewer_State.Outcome := Viewer_State.Target (Store, Found (1), Path, "pdf", Replace);
      begin
         case Check is
            when Viewer_State.Ready => null;
            when Viewer_State.Exists => return Target_Exists;
            when Viewer_State.Refused => return Target_Refused;
            when others => return Failed;
         end case;
      end;
      P.Write (Count, Read'Access, Emit'Access, Result, Size);
      if Result = Pdflib.Invalid_Argument or else Result = Pdflib.Resource_Limit_Exceeded then
         Failed_Name := To_Unbounded_String (D.Simple_Name (Found (Reading)));
         return Bad_Picture;
      elsif Result /= Pdflib.Success then
         return Failed;
      end if;
      return (if Viewer_Files.Write_Parts (Path, Replace and then not Hostkit.Fs.Entry_Is_Absent (Path), Fill'Access)
              then Written else Failed);
   end Make;

end Viewer_Picture_PDFs;
