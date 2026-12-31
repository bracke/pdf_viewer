with Ada.IO_Exceptions;
with Ada.Streams;
with Ada.Directories;
with CryptoLib.OS_Random;
with GNAT.OS_Lib;
with Hostkit.Fs;
with Hostkit.Metadata;
with Hostkit.Private_Paths;
with Hostkit.Regular_Files;
with Hostkit.Durability;

package body Viewer_Files is
   use Ada.Strings.Unbounded;
   package FS renames Hostkit.Fs;
   package OS renames GNAT.OS_Lib;
   use type OS.File_Descriptor, Hostkit.Locks.Lock_Outcome, Hostkit.Durability.Outcome;

   function Directory return String is
      Base : constant String := FS.Config_Directory;
   begin
      return (if Base = "" then "" else Base & "/pdf_viewer");
   end Directory;

   overriding procedure Finalize (Store : in out Owner) is
   begin
      Hostkit.Locks.Release (Store.Guard);
      Store.Root := Null_Unbounded_String;
   end Finalize;

   procedure Release (Store : in out Owner) is
   begin
      Finalize (Store);
   end Release;

   function Folder (Store : Owner) return String is (To_String (Store.Root));

   function Writable (Store : Owner) return Boolean is (Hostkit.Locks.Is_Held (Store.Guard));

   function Acquire (Store : in out Owner; Path : String) return Boolean is
   begin
      Finalize (Store);
      if Path = "" or else FS.Is_Link (Path) or else not Hostkit.Private_Paths.Ensure_Directory (Path)
      then
         return False;
      end if;
      Store.Root := To_Unbounded_String (Path & "/");
      if FS.Is_Link (Path & "/writer.lock")
        or else Hostkit.Locks.Acquire (Path & "/writer.lock", Hostkit.Locks.Lock_Exclusive,
                                       False, Store.Guard) /= Hostkit.Locks.Lock_Ok
      then
         return False;
      end if;
      return True;
   exception
      when Ada.Directories.Name_Error | Ada.Directories.Use_Error | Ada.IO_Exceptions.Device_Error =>
         Finalize (Store);
         return False;
   end Acquire;

   function Random_ID return String is
      Bytes : Ada.Streams.Stream_Element_Array (1 .. 16);
      OK : Boolean;
      Hex : constant String := "0123456789abcdef";
      Value : String (1 .. 32);
      J : Positive := 1;
   begin
      CryptoLib.OS_Random.Fill_OS (Bytes, OK);
      if not OK then
         raise File_Error;
      end if;
      for B of Bytes loop
         Value (J) := Hex (1 + Natural (B) / 16);
         Value (J + 1) := Hex (1 + Natural (B) mod 16);
         J := J + 2;
      end loop;
      return Value;
   end Random_ID;

   function Read (Path : String; Maximum : Positive := 1_048_576) return Unbounded_String is
      Supported : Boolean;
      FD : OS.File_Descriptor := Hostkit.Regular_Files.Open_Read (Path, False, Supported);
      Buffer : String (1 .. 8192);
      Count : Integer;
      Value : Unbounded_String;
   begin
      if FD = OS.Invalid_FD then
         raise File_Error;
      end if;
      loop
         Count := OS.Read (FD, Buffer'Address, Buffer'Length);
         exit when Count = 0;
         if Count < 0 or else Count > Maximum - Length (Value) then
            raise File_Error;
         end if;
         Append (Value, Buffer (1 .. Count));
      end loop;
      OS.Close (FD);
      FD := OS.Invalid_FD;
      return Value;
   exception
      when others =>  --  AQ: audited exception boundary. Close the input and wipe what was read before propagating.
         if FD /= OS.Invalid_FD then
            OS.Close (FD);
         end if;
         Buffer := [others => ASCII.NUL];
         for I in 1 .. Length (Value) loop
            Replace_Element (Value, I, ASCII.NUL);
         end loop;
         raise;
   end Read;

   function Write (Path, Data : String; Replace : Boolean := False) return Boolean is
      procedure Whole (Put : not null access procedure (Part : String); Ok : out Boolean) is
      begin
         Put (Data);
         Ok := True;
      end Whole;
   begin
      return Write_Parts (Path, Replace, Whole'Access);
   end Write;

   function Write_Parts
     (Path : String; Replace : Boolean;
      Fill : not null access procedure (Put : not null access procedure (Data : String); Ok : out Boolean);
      Mode : Natural := 8#600#)
      return Boolean
   is
      function Publish return Boolean is
         Dir : constant String := Ada.Directories.Containing_Directory (Path);
         Temp : constant String := Dir & "/.pdf_viewer-" & Random_ID;
         FD : OS.File_Descriptor := Hostkit.Regular_Files.Create_New (Temp, 8#600#);
         Written : Boolean := True;
         Filled, Closed : Boolean;
         Published : Boolean := False;
         procedure Put (Data : String) is
         begin
            Written := Written and then OS.Write (FD, Data'Address, Data'Length) = Data'Length;
         end Put;
      begin
         if FD = OS.Invalid_FD then
            return False;
         end if;
         Fill (Put'Access, Filled);
         Written := Written and then Filled
           and then Hostkit.Durability.Sync_Descriptor (Integer (FD)) = Hostkit.Durability.Synced;
         OS.Close (FD, Closed);
         FD := OS.Invalid_FD;
         if Written and then Closed and then (Mode = 8#600# or else Hostkit.Metadata.Set_Permissions (Temp, Mode))
           and then (if Replace then not FS.Is_Link (Path) and then FS.Replace_File (Temp, Path)
            else FS.Move_No_Replace (Temp, Path))
         then
            Published := True;
            return Hostkit.Durability.Sync_Directory (Dir) /= Hostkit.Durability.Failed;
         end if;
         Written := FS.Delete_File (Temp);
         return False;
      exception
         when others =>  --  AQ: audited exception boundary. Release unpublished output and propagate.
            if FD /= OS.Invalid_FD then
               OS.Close (FD);
            end if;
            if not Published then
               Written := FS.Delete_File (Temp);
            end if;
            raise;
      end Publish;
   begin
      return Path /= "" and then Publish;
   exception
      when File_Error | Ada.Directories.Name_Error | Ada.Directories.Use_Error | Ada.IO_Exceptions.Device_Error =>
         return False;
   end Write_Parts;
end Viewer_Files;
