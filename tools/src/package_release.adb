with Ada.Directories;
with Hostkit.Fs;
with Payload;
with Ada.Strings.Unbounded;
with Pdf_Viewer_Config;
with Hostkit.Host;
with GNAT.OS_Lib;
with Imagelib.Encoding;
with Project_Tools.Files; use Project_Tools.Files;
with Project_Tools.Processes; use Project_Tools.Processes;

procedure Package_Release is
   use type Imagelib.Outcome, Hostkit.Host.Kind;
   Base : constant String := "obj/package/pdf_viewer-" & Pdf_Viewer_Config.Crate_Version & "-linux/";
   SVG : constant String := "share/icons/hicolor/scalable/apps/pdf_viewer.svg";
   Desktop : constant String := "share/applications/pdf_viewer.desktop";
   Source : constant String := Read_Raw_File (SVG);
   Drawing : constant Imagelib.Byte_Array := [for C of Source => Character'Pos (C)];
   Check : constant Boolean := Has_Argument ("--check");
   procedure Ensure_Parent (Path : String) is
   begin
      Ada.Directories.Create_Path (Ada.Directories.Containing_Directory (Path));
   end Ensure_Parent;
   procedure Stage (Path : String) is
   begin
      if not Check then
         Ensure_Parent (Base & Path);
         Copy_File (Path, Base & Path);
      end if;
      Require_File (Base & Path, "missing runtime file");
      if not Payload.Same (Base & Path, Path) then
         raise Program_Error with "stale " & Path;
      end if;
   end Stage;
   procedure Icon (Path : String; Bytes : Imagelib.Byte_Array) is
      Content : Ada.Strings.Unbounded.Unbounded_String;
      Buffer : String (1 .. 8192);
      Used : Natural := 0;
   begin
      for B of Bytes loop
         Used := Used + 1;
         Buffer (Used) := Character'Val (B);
         if Used = Buffer'Last then
            Ada.Strings.Unbounded.Append (Content, Buffer);
            Used := 0;
         end if;
      end loop;
      Ada.Strings.Unbounded.Append (Content, Buffer (1 .. Used));
      if not Check then
         Ensure_Parent (Path);
         Write_Raw_File (Path, Ada.Strings.Unbounded.To_String (Content));
      end if;
      if Read_Raw_File (Path) /= Ada.Strings.Unbounded.To_String (Content) then
         raise Program_Error with "stale generated icon";
      end if;
   end Icon;
   procedure Verify_Tree (Relative : String) is
      use Ada.Directories;
      procedure Inspect (Entry_Info : Directory_Entry_Type) is
         Name : constant String := Simple_Name (Entry_Info);
         Path : constant String := Relative & Name;
      begin
         if Name in "." | ".." then
            return;
         elsif Hostkit.Fs.Is_Link (Base & Path) then
            raise Program_Error with "linked payload " & Path;
         elsif Kind (Entry_Info) = Directory then
            Verify_Tree (Path & "/");
         elsif Kind (Entry_Info) /= Ordinary_File
           or else (Path /= "pdf_viewer_setup" and then (for all Item of Payload.Files => Item.all /= Path))
         then
            raise Program_Error with "unexpected package member " & Path;
         end if;
      end Inspect;
   begin
      Search (Base & Relative, "*", [others => True], Inspect'Access);
   end Verify_Tree;
   Image : Imagelib.Image;
   Status : Imagelib.Outcome;
   procedure Check_Install is
   begin
      declare
         Temp : constant String := Hostkit.Fs.Create_Temporary_Directory ("pdf_viewer-install");
         Prefix : constant String := Temp & "/installed";
      begin
         if Temp = "" then
            raise Program_Error with "temporary directory unavailable";
         end if;
         Run ("install", Base, "./pdf_viewer_setup", Arguments ([Argument ("--install"), Argument (Prefix)]));
         Run ("installed reader", Temp, Prefix & "/bin/pdf_viewer",
              Arguments ([Argument ("--headless-gui"),
                          Argument (Ada.Directories.Full_Name ("tests/fixtures/basic.pdf"))]));
         Write_Raw_File (Prefix & "/README.md", "local edit");
         if Run_Status ("reject changed prefix", Base, "./pdf_viewer_setup",
                        Arguments ([Argument ("--uninstall"), Argument (Prefix)])) = 0
           or else not Payload.Same (Prefix & "/bin/pdf_viewer", Base & "bin/pdf_viewer")
           or else Read_Raw_File (Prefix & "/README.md") /= "local edit"
         then
            raise Program_Error with "uninstall failed to preserve changes";
         end if;
         Copy_File (Base & "README.md", Prefix & "/README.md");
         Write_Raw_File (Prefix & "/unrelated", "retain");
         Run ("uninstall", Base, "./pdf_viewer_setup", Arguments ([Argument ("--uninstall"), Argument (Prefix)]));
         if Read_Raw_File (Prefix & "/unrelated") /= "retain"
           or else not Hostkit.Fs.Delete_File (Prefix & "/unrelated")
           or else not Hostkit.Fs.Delete_Empty_Directory (Prefix)
           or else not Hostkit.Fs.Delete_Empty_Directory (Temp)
         then
            raise Program_Error with "installation left files behind";
         end if;
      end;
   end Check_Install;

begin
   if Hostkit.Host.Current /= Hostkit.Host.Linux or else not Has_Line (Desktop, "Exec=pdf_viewer %F")
     or else not Has_Line (Desktop, "MimeType=application/pdf;")
     or else not Has_Line (Desktop, "Icon=pdf_viewer")
   then
      raise Program_Error with "invalid desktop entry or unsupported platform";
   end if;
   if Hostkit.Fs.Is_Link ("obj/package") or else Hostkit.Fs.Is_Link (Base (1 .. Base'Last - 1)) then
      raise Program_Error with "linked package directory";
   end if;
   if Directory_Exists (Base) then
      Verify_Tree ("");
   end if;
   for I in Payload.Files'First .. Payload.Files'Last - 1 loop
      Stage (Payload.Files (I).all);
   end loop;
   if not Check then
      Copy_File ("tools/bin/pdf_viewer_setup", Base & "pdf_viewer_setup");
      GNAT.OS_Lib.Set_Executable (Base & "pdf_viewer_setup");
      GNAT.OS_Lib.Set_Executable (Base & "bin/pdf_viewer");
   end if;
   if not Payload.Same ("tools/bin/pdf_viewer_setup", Base & "pdf_viewer_setup") then
      raise Program_Error with "stale installer";
   end if;
   Imagelib.Decode (Drawing, Image, Status, Max_Side => 256, Upscale => True);
   if Status /= Imagelib.Decoded or else Image.Width /= 256 then
      raise Program_Error with "cannot draw icon";
   end if;
   Icon (Base & Payload.Files (Payload.Files'Last).all, Imagelib.Encoding.To_PNG (Image));
   Icon ("obj/package/icons/pdf_viewer.ico", Imagelib.Encoding.Windows_Icon (Drawing));
   Icon ("obj/package/icons/pdf_viewer.icns", Imagelib.Encoding.Mac_Icon (Drawing));
   Verify_Tree ("");
   Run ("packaged version", Base, "./bin/pdf_viewer", Arguments ([Argument ("--version")]));
   Run ("packaged catalogue", Base, "./bin/pdf_viewer", Arguments ([Argument ("--headless-smoke")]));
   Run ("packaged reader", Base, "./bin/pdf_viewer",
        Arguments ([Argument ("--headless-gui"),
                    Argument (Ada.Directories.Full_Name ("tests/fixtures/basic.pdf"))]));
   Check_Install;
end Package_Release;
