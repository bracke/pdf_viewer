with Ada.Finalization;
with Ada.Strings.Unbounded;
private with Hostkit.Locks;

--  Private local files, adapted from Books.Files.
package Viewer_Files is
   --  Process lock released on finalization.
   type Owner is limited private;
   --  Locate the application store.
   --  @return Private viewer configuration directory.
   function Directory return String;
   --  Open a store and try to acquire its nonblocking writer lock.
   --  @param Store Lock holder.
   --  @param Path Viewer directory.
   --  @return Whether the directory can be written.
   function Acquire (Store : in out Owner; Path : String) return Boolean;
   --  Check the writer lock.
   --  @param Store Lock holder.
   --  @return True only while holding the writer lock.
   function Writable (Store : Owner) return Boolean;
   --  Release the writer lock and forget the folder, so the folder can be removed; Acquire takes it again.
   --  @param Store Lock holder.
   procedure Release (Store : in out Owner);
   --  Retrieve the directory prefix.
   --  @param Store Open store.
   --  @return Directory with separator, or empty when unavailable.
   function Folder (Store : Owner) return String;
   --  Generate a mark or temporary file identifier.
   --  @return A fresh 128-bit identifier in hexadecimal.
   function Random_ID return String;
   --  Read a bounded regular file.
   --  @param Path Local file.
   --  @param Maximum Byte cap.
   --  @return File data.
   function Read (Path : String; Maximum : Positive := 1_048_576) return Ada.Strings.Unbounded.Unbounded_String;
   --  Sync a private temporary file, move into place and sync the directory.
   --  @param Path Destination.
   --  @param Data Bytes to write.
   --  @param Replace Allow replacing a regular file.
   --  @return Whether all supported operations succeeded.
   function Write (Path, Data : String; Replace : Boolean := False) return Boolean;
   --  Like Write, with the bytes produced in parts.
   --  @param Path Destination.
   --  @param Replace Allow replacing a regular file.
   --  @param Fill Calls Put with each part in order, then sets Ok; nothing is published unless Ok is True.
   --  @param Mode Permission bits of the published file; other than the owner-only default they are set exactly.
   --  @return Whether Fill succeeded and all supported operations succeeded.
   function Write_Parts
     (Path : String; Replace : Boolean;
      Fill : not null access procedure (Put : not null access procedure (Data : String); Ok : out Boolean);
      Mode : Natural := 8#600#)
      return Boolean;
   --  File access or identifier generation failed.
   File_Error : exception;
private
   type Owner is new Ada.Finalization.Limited_Controlled with record
      Root : Ada.Strings.Unbounded.Unbounded_String;
      Guard : Hostkit.Locks.Lock;
   end record;
   --  Release the process lock.
   --  @param Store Lock holder.
   overriding procedure Finalize (Store : in out Owner);
end Viewer_Files;
