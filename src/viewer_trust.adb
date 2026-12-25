with Ada.Directories;
with Ada.IO_Exceptions;
with Ada.Streams;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with CryptoLib.Hashes;
with CryptoLib.PEM;
with Hostkit.Durability;
with Hostkit.Fs;
with Pdflib;
with Pdflib.Signatures;

package body Viewer_Trust is
   use type Viewer_State.Outcome;
   use type Pdflib.Status;
   use type CryptoLib.PEM.Decode_Status;
   use type Ada.Streams.Stream_Element_Offset;
   use type Hostkit.Fs.Entry_Kind;
   use type Hostkit.Durability.Outcome;
   package Dirs renames Ada.Directories;
   package FS renames Hostkit.Fs;
   Prefix : constant String := "trusted-";
   Suffix : constant String := ".der";

   function Accepted (DER : Pdflib.Byte_Array) return Boolean is
      Store : Pdflib.Signatures.Trust_Store := Pdflib.Signatures.Empty_Store;
      Code : Pdflib.Status;
   begin
      Store.Add_Trust_Anchor (DER, Code);
      return Code = Pdflib.Success;
   end Accepted;

   function Bytes (Data : String) return Pdflib.Byte_Array is
     ([for I in 1 .. Data'Length => Character'Pos (Data (Data'First + I - 1))]);

   function Decode (Data : String; Found : out Viewer_Signatures.Anchor_Lists.Vector) return Boolean is
      Label : constant String := CryptoLib.PEM.Certificate_Label;
   begin
      Found.Clear;
      if Ada.Strings.Fixed.Index (Data, "-----BEGIN") = 0 then
         if Data'Length = 0 or else not Accepted (Bytes (Data)) then
            return False;
         end if;
         Found.Append (Bytes (Data));
         return True;
      end if;
      declare
         Count : constant Natural := CryptoLib.PEM.Block_Count (Data, Label);
         From : Positive := Data'First;
         Output : Ada.Streams.Stream_Element_Array (1 .. Ada.Streams.Stream_Element_Offset
                                                    (CryptoLib.PEM.Maximum_Decoded_Length (Data)));
         Last : Ada.Streams.Stream_Element_Offset;
         Code : CryptoLib.PEM.Decode_Status;
      begin
         if Count = 0 or else Count > Most_Certificates then
            return False;
         end if;
         for I in 1 .. Count loop
            CryptoLib.PEM.Decode_Block (Data, Label, From, Output, Last, Code);
            if Code /= CryptoLib.PEM.Ok then
               return False;
            end if;
            declare
               DER : constant Pdflib.Byte_Array :=
                 [for K in 1 .. Natural (Last - Output'First + 1) =>
                    Pdflib.Byte (Output (Output'First + Ada.Streams.Stream_Element_Offset (K - 1)))];
            begin
               if not Accepted (DER) then
                  return False;
               end if;
               Found.Append (DER);
            end;
         end loop;
         return True;
      end;
   end Decode;

   function Text (DER : Pdflib.Byte_Array) return String is
     ([for I in DER'Range => Character'Val (DER (I))]);

   function Name_Of (DER : Pdflib.Byte_Array) return String is
      Hex : constant String := "0123456789abcdef";
      Data : constant Ada.Streams.Stream_Element_Array :=
        [for I in 1 .. Ada.Streams.Stream_Element_Offset (DER'Length) =>
           Ada.Streams.Stream_Element (DER (DER'First + Natural (I) - 1))];
      Digest : constant CryptoLib.Hashes.SHA256_Digest := CryptoLib.Hashes.SHA256 (Data);
      Image : String (1 .. 64);
   begin
      for I in Digest'Range loop
         Image (2 * I - 1) := Hex (Natural (Digest (I)) / 16 + 1);
         Image (2 * I) := Hex (Natural (Digest (I)) mod 16 + 1);
      end loop;
      return Prefix & Image & Suffix;
   end Name_Of;

   procedure Each (Store : Viewer_Files.Owner; Visit : not null access procedure (Path : String)) is
      Count : Natural := 0;
      procedure Take (Item : Dirs.Directory_Entry_Type) is
      begin
         Count := Count + 1;
         if Count <= Most_Certificates then
            Visit (Dirs.Full_Name (Item));
         end if;
      end Take;
   begin
      if Viewer_Files.Folder (Store) /= "" then
         Dirs.Search (Viewer_Files.Folder (Store), Prefix & "*" & Suffix,
                      [Dirs.Ordinary_File => True, others => False], Take'Access);
      end if;
   end Each;

   function Load (Store : Viewer_Files.Owner) return Viewer_Signatures.Anchor_Lists.Vector is
      Result : Viewer_Signatures.Anchor_Lists.Vector;
      procedure Read (Path : String) is
      begin
         if not FS.Is_Link (Path) then
            declare
               Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Path, Largest_File));
            begin
               if Data'Length > 0 and then Accepted (Bytes (Data)) then
                  Result.Append (Bytes (Data));
               end if;
            end;
         end if;
      exception
         when Viewer_Files.File_Error => null;  --  AQ: audited exception boundary. Leave an unreadable file out.
      end Read;
   begin
      Each (Store, Read'Access);
      return Result;
   exception
      when Viewer_Files.File_Error | Dirs.Name_Error | Dirs.Use_Error | Ada.IO_Exceptions.Device_Error =>
         return Result;
   end Load;

   function Add
     (Store : Viewer_Files.Owner; Path : String; Anchors : out Viewer_Signatures.Anchor_Lists.Vector)
      return Viewer_State.Outcome
   is
      Found : Viewer_Signatures.Anchor_Lists.Vector;
   begin
      Anchors := Load (Store);
      if not Viewer_Files.Writable (Store) then
         return Viewer_State.Read_Only;
      elsif Path'Length = 0 or else FS.Kind_Of (Path) /= FS.Ordinary_File_Entry
        or else not Decode (Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Path, Largest_File)), Found)
        or else Natural (Anchors.Length) + Natural (Found.Length) > Most_Certificates
      then
         return Viewer_State.Refused;
      end if;
      for DER of Found loop
         if not Viewer_Files.Write (Viewer_Files.Folder (Store) & Name_Of (DER), Text (DER), Replace => True) then
            return Viewer_State.Failed;
         end if;
      end loop;
      Anchors := Load (Store);
      return Viewer_State.Ready;
   exception
      when Viewer_Files.File_Error | Dirs.Name_Error | Dirs.Use_Error | Ada.IO_Exceptions.Device_Error =>
         return Viewer_State.Failed;
   end Add;

   function Forget (Store : Viewer_Files.Owner) return Viewer_State.Outcome is
      Ok : Boolean := True;
      procedure Remove (Path : String) is
      begin
         Ok := Ok and then (FS.Is_Link (Path) or else FS.Delete_File (Path));
      end Remove;
   begin
      if not Viewer_Files.Writable (Store) then
         return Viewer_State.Read_Only;
      end if;
      Each (Store, Remove'Access);
      return (if Ok and then Hostkit.Durability.Sync_Directory (Viewer_Files.Folder (Store))
                             /= Hostkit.Durability.Failed
              then Viewer_State.Ready else Viewer_State.Failed);
   exception
      when Viewer_Files.File_Error | Dirs.Name_Error | Dirs.Use_Error | Ada.IO_Exceptions.Device_Error =>
         return Viewer_State.Failed;
   end Forget;
end Viewer_Trust;
