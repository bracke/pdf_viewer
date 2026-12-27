with Ada.Command_Line;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Text_IO;

--  Stands in for the system's sound program in the tests, so nothing is heard. It appends
--  "start", the size of the file it was given and that file's first four bytes to the file
--  FAKE_SOUND_LOG names, then waits up to 30 seconds to be stopped, as a playing program would.
procedure Fake_Sound is
   package Cl renames Ada.Command_Line;
   package Env renames Ada.Environment_Variables;
   package D renames Ada.Directories;
   Log_Path : constant String := (if Env.Exists ("FAKE_SOUND_LOG") then Env.Value ("FAKE_SOUND_LOG") else "");
   Log : Ada.Text_IO.File_Type;
   Input : Ada.Text_IO.File_Type;
   Head : String (1 .. 4) := [others => ' '];
begin
   if Log_Path /= "" and then Cl.Argument_Count = 1 and then D.Exists (Cl.Argument (1)) then
      Ada.Text_IO.Open (Input, Ada.Text_IO.In_File, Cl.Argument (1));
      for C of Head loop
         Ada.Text_IO.Get_Immediate (Input, C);
      end loop;
      Ada.Text_IO.Close (Input);
      if D.Exists (Log_Path) then
         Ada.Text_IO.Open (Log, Ada.Text_IO.Append_File, Log_Path);
      else
         Ada.Text_IO.Create (Log, Ada.Text_IO.Out_File, Log_Path);
      end if;
      Ada.Text_IO.Put_Line (Log, "start" & D.File_Size'Image (D.Size (Cl.Argument (1))) & " " & Head);
      Ada.Text_IO.Close (Log);
   end if;
   delay 30.0;
end Fake_Sound;
