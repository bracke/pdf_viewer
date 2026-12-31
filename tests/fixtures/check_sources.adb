with Ada.Directories;
with Ada.Strings.Fixed;
with Fixture_PDFs;
with GNAT.OS_Lib;
with Hostkit.Fs;
with Hostkit.Host;
with Pdflib; use Pdflib;
with Pdflib.Contexts;
with Pdflib.Documents;
with Viewer_Sources;

--  Replacement and mutation operate on disposable synthetic documents only.
procedure Check_Sources is
   package OS renames GNAT.OS_Lib;
   use type OS.File_Descriptor;
   FD : OS.File_Descriptor := OS.Invalid_FD;
   Name : OS.String_Access;
   Source : aliased Viewer_Sources.File;
   Context : Contexts.Context;
   Doc, Memory : Documents.Document;
   Data : constant Byte_Array := Fixture_PDFs.Basic;
   Raw : constant String := [for B of Data => Character'Val (B)];
   Offset : constant Natural := Ada.Strings.Fixed.Index (Raw, "Reader");
   Modified : constant String := "Edited";
   Result : Status;
   Expected, Digest : Documents.Source_Digest;
   Created : Boolean := False;

   procedure Require (OK : Boolean; Step : String) is
   begin
      if not OK then
         raise Program_Error with Step;
      end if;
   end Require;

   procedure Cleanup is
   begin
      Doc.Close;
      Source.Close;
      if FD /= OS.Invalid_FD then
         OS.Close (FD);
         FD := OS.Invalid_FD;
      end if;
      if Created then
         Created := False;
         Ada.Directories.Delete_File (Name.all);
      end if;
      OS.Free (Name);
   end Cleanup;

   procedure Open is
   begin
      Source.Acquire (Name.all, Result);
      Require (Result = Success and then Source.Current, "acquire");
      Doc.Open_Source (Source'Unchecked_Access, Context, Result, Repair => False);
      Require (Result = Success and then Doc.Source_Current, "open checked");
   end Open;

   procedure Reject_Stale is
   begin
      Require (not Doc.Source_Current, "version must change");
      Doc.Fingerprint (Digest, Result);
      Require (Result = IO_Error and then Digest = Documents.Source_Digest'(others => 0),
               "no stale digest");
   end Reject_Stale;
begin
   Context.Create (Result => Result);
   Require (Result = Success, "context");
   Memory.Open_Memory (Data, Context, Result, Repair => False);
   Require (Result = Success, "reference");
   Memory.Fingerprint (Expected, Result);
   Require (Result = Success, "reference digest");
   Memory.Close;

   Source.Acquire ("", Result);
   Require (Result = Invalid_Argument and then not Source.Current, "empty path");
   OS.Create_Temp_File (FD, Name);
   Created := FD /= OS.Invalid_FD;
   Require (Created and then Offset > 0 and then OS.Write (FD, Data'Address, Data'Length) = Data'Length, "scratch");
   Open;
   Doc.Fingerprint (Digest, Result);
   Require (Result = Success and then Digest = Expected, "same bytes");
   delay 0.02;
   OS.Lseek (FD, Long_Integer (Offset - 1), OS.Seek_Set);
   Require (OS.Write (FD, Modified'Address, Modified'Length) = Modified'Length, "same size write");
   OS.Close (FD);
   FD := OS.Invalid_FD;
   Reject_Stale;
   Doc.Close;
   Source.Close;

   Open;
   Doc.Fingerprint (Digest, Result);
   Require (Result = Success and then Digest /= Expected, "fresh open");
   declare
      Other : OS.String_Access;
      New_FD : OS.File_Descriptor;
      Moved : Boolean;
   begin
      OS.Create_Temp_File (New_FD, Other);
      Require (New_FD /= OS.Invalid_FD, "replacement");
      declare
         Written : constant Integer := OS.Write (New_FD, Data'Address, Data'Length);
      begin
         OS.Close (New_FD);
         Require (Written = Data'Length, "replacement write");
         Moved := Hostkit.Fs.Replace_File (Other.all, Name.all);
         --  Windows refuses to replace a file that is open without shared deletion, so there nothing can take
         --  the open document's place; elsewhere the replacement must be seen.
         Require (Moved or else Hostkit.Host."=" (Hostkit.Host.Current, Hostkit.Host.Windows), "replacement rename");
         if not Moved then
            Ada.Directories.Delete_File (Other.all);
         end if;
      exception
         when others =>  --  AQ: audited exception boundary. Remove the replacement and propagate.
            if Ada.Directories.Exists (Other.all) then
               Ada.Directories.Delete_File (Other.all);
            end if;
            OS.Free (Other);
            raise;
      end;
      OS.Free (Other);
      if Moved then
         Reject_Stale;
      end if;
   end;
   Cleanup;
exception
   when others =>  --  AQ: audited exception boundary. Close the document and remove the scratch file.
      Cleanup;
      raise;
end Check_Sources;
