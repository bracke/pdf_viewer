with Ada.Command_Line;
with Ada.Directories;
with Fixture_PDFs;
with Project_Tools.Files;
procedure Make_Fixture is
   procedure Write (Name : String; Bytes : String) is
      Path : constant String := "tests/fixtures/" & Name & ".pdf";
   begin
      if Ada.Directories.Exists (Path) then
         if Project_Tools.Files.Read_Raw_File (Path) /= Bytes then
            raise Program_Error with "fixture drift " & Path;
         end if;
      elsif Ada.Command_Line.Argument_Count = 0 then
         Project_Tools.Files.Write_Raw_File (Path, Bytes);
      else
         raise Program_Error with "missing fixture " & Path;
      end if;
   end Write;
begin
   Write ("basic", [for B of Fixture_PDFs.Basic => Character'Val (B)]);
   Write ("mixed", [for B of Fixture_PDFs.Mixed => Character'Val (B)]);
end Make_Fixture;
