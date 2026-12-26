with Ada.Command_Line;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Text_IO;

--  Stands in for CUPS's lp and lpstat in the tests, so nothing reaches a printer. As lpstat
--  (-e or -d) it names two printers, office and home, home the default. As lp it writes its
--  arguments and LC_ALL, one a line, to the file FAKE_SPOOLER_LOG names, and copies every
--  argument that is a file beside it as spooled-N with its extension. It exits with the status
--  FAKE_SPOOLER_EXIT gives, 0 when unset.
procedure Fake_Spooler is
   package Cl renames Ada.Command_Line;
   package Env renames Ada.Environment_Variables;
   package D renames Ada.Directories;
   use type D.File_Kind;
   Log_Path : constant String := (if Env.Exists ("FAKE_SPOOLER_LOG") then Env.Value ("FAKE_SPOOLER_LOG") else "");
   Log : Ada.Text_IO.File_Type;
   Copied : Natural := 0;
   function Image (N : Natural) return String is
      Text : constant String := N'Image;
   begin
      return Text (Text'First + 1 .. Text'Last);
   end Image;
begin
   if Cl.Argument_Count = 1 and then Cl.Argument (1) = "-e" then
      Ada.Text_IO.Put_Line ("office");
      Ada.Text_IO.Put_Line ("home");
   elsif Cl.Argument_Count = 1 and then Cl.Argument (1) = "-d" then
      Ada.Text_IO.Put_Line ("system default destination: home");
   elsif Log_Path /= "" then
      Ada.Text_IO.Create (Log, Ada.Text_IO.Out_File, Log_Path);
      Ada.Text_IO.Put_Line (Log, "LC_ALL=" & (if Env.Exists ("LC_ALL") then Env.Value ("LC_ALL") else ""));
      for I in 1 .. Cl.Argument_Count loop
         Ada.Text_IO.Put_Line (Log, Cl.Argument (I));
         if D.Exists (Cl.Argument (I)) and then D.Kind (Cl.Argument (I)) = D.Ordinary_File then
            Copied := Copied + 1;
            D.Copy_File (Cl.Argument (I), D.Containing_Directory (Log_Path) & "/spooled-"
                         & Image (Copied) & "." & D.Extension (Cl.Argument (I)));
         end if;
      end loop;
      Ada.Text_IO.Close (Log);
   end if;
   Cl.Set_Exit_Status
     (Cl.Exit_Status'Value (if Env.Exists ("FAKE_SPOOLER_EXIT") then Env.Value ("FAKE_SPOOLER_EXIT") else "0"));
end Fake_Spooler;
