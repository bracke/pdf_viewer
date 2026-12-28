with Ada.Environment_Variables;
with Ada.Text_IO;
with Viewer_Sound;

separate (Desktop_Checks)
--  A video embedded through a Screen annotation: listed when the document opens, played from the button on
--  its place on the page, its frames drawn there, paused and resumed from the same button, and its sound
--  handed to a fake sound program (tests/bin/fake_sound), so nothing is heard. Closing the tab of the ended
--  clip, which still holds the player, stops it: the same file dropped in again offers to play its clip.
procedure Media_Check is
   Folder : constant String := Ada.Directories.Full_Name (".") & "/media-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/movie.pdf";
   Log : constant String := Folder & "/sound.log";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage : Natural := 0;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   --  The enabled button named Name, else 0.
   function Button (Name : String) return Natural is
   begin
      for I in 1 .. Tree.Last_Index loop
         if Guikit.Draw."=" (Tree (I).Role, Guikit.Draw.Role_Button)
           and then Ada.Strings.Unbounded.To_String (Tree (I).Name) = Name and then Tree (I).Enabled
         then
            return I;
         end if;
      end loop;
      return 0;
   end Button;
   --  Whether the button Name describes itself as starting with Value and naming a frame size.
   function Described (Name, Value : String; Frame : Boolean := True) return Boolean is
     (Button (Name) > 0 and then Ada.Strings.Unbounded.Index (Tree (Button (Name)).Description, Value) = 1
      and then (not Frame or else Ada.Strings.Unbounded.Index (Tree (Button (Name)).Description, " x ") > 0));
   function Play return String is (Text ("play_media") & "  clip.avi");
   function Pause return String is (Text ("pause_media") & "  clip.avi");
   function Starts return Natural is
      File : Ada.Text_IO.File_Type;
      Count : Natural := 0;
   begin
      if Ada.Directories.Exists (Log) then
         Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Log);
         while not Ada.Text_IO.End_Of_File (File) loop
            if Ada.Text_IO.Get_Line (File)'Length > 0 then
               Count := Count + 1;
            end if;
         end loop;
         Ada.Text_IO.Close (File);
      end if;
      return Count;
   end Starts;
   procedure Inspect
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 4_000, "bounded media check" & Stage'Image);
      case Stage is
         when 0 =>
            if Button (Play) > 0 then
               Send.Activate := Button (Play);
               Stage := 1;
            end if;
         when 1 =>
            --  Pausing kills the sound program, so it is first given time to log that it started.
            if Described (Pause, Text ("media_playing")) and then Starts >= 1 then
               Send.Activate := Button (Pause);
               Stage := 2;
            end if;
         when 2 =>
            if Described (Pause, Text ("media_paused")) then
               Send.Activate := Button (Pause);
               Stage := 3;
            end if;
         when 3 =>
            if Described (Pause, Text ("media_ended")) then
               Send.Key := Glfw.Input.Keys.W;
               Send.Primary := True;
               Stage := 6;
            end if;
         when 6 =>
            if Button (Play) = 0 and then Button (Pause) = 0 then
               Send.Drop_Path := Ada.Strings.Unbounded.To_Unbounded_String (Source);
               Stage := 7;
            end if;
         when 7 =>
            Assert (Button (Pause) = 0, "a closed tab's clip still plays in the reopened document");
            if Button (Play) > 0 then
               Send.Stop := True;
               Stage := 8;
            end if;
         when others => null;
      end case;
   end Inspect;
   function Video return String is
      use Ada.Streams.Stream_IO;
      Input : File_Type;
   begin
      Open (Input, In_File, Root & "tests/fixtures/media/avi_mjpeg_audio_32x16.avi");
      declare
         Data : Ada.Streams.Stream_Element_Array (1 .. Ada.Streams.Stream_Element_Offset (Size (Input)));
         Last : Ada.Streams.Stream_Element_Offset;
      begin
         Read (Input, Data, Last);
         Close (Input);
         return [for B of Data (1 .. Last) => Character'Val (B)];
      end;
   end Video;
   W : Pdflib.Testing.Writer.Writer;
begin
   Ada.Directories.Create_Directory (Folder);
   Ada.Environment_Variables.Set ("FAKE_SOUND_LOG", Log);
   Viewer_Sound.Program := Ada.Strings.Unbounded.To_Unbounded_String
     (Ada.Directories.Full_Name (Root & "tests/bin/fake_sound"));
   W.Header;
   W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
   W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
   W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 300] /Resources << >> /Annots [4 0 R] >>");
   W.Object (4, "<< /Type /Annot /Subtype /Screen /Rect [50 50 250 150] /A << /S /Rendition /R << /S /MR"
             & " /C << /S /MCD /CT (video/avi) /D 5 0 R >> >> >> >>");
   W.Object (5, "<< /Type /Filespec /F (clip.avi) /EF << /F 6 0 R >> >>");
   W.Stream (6, "/Type /EmbeddedFile", Video);
   W.Classic_Xref ("<< /Size 7 /Root 1 0 R >>");
   declare
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Source);
      Pdflib.Byte_Array'Write (Stream (Output), Pdflib.Testing.Writer.Bytes (W));
      Close (Output);
   end;
   Inputs.Append (Source);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 8,
           "video played, paused and resumed on its page" & Stage'Image);
   --  The sound program writes its line once it runs, which may be a moment after the window closed.
   for Step in 1 .. 300 loop
      exit when Starts >= 2;
      delay 0.01;
   end loop;
   Assert (Starts >= 2, "sound started, and again on resuming:" & Starts'Image);
   Viewer_Sound.Program := Ada.Strings.Unbounded.Null_Unbounded_String;
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      Viewer_Sound.Program := Ada.Strings.Unbounded.Null_Unbounded_String;
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Media_Check;
