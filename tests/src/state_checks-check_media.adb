with Ada.Containers;
with Ada.Environment_Variables;
with Ada.Real_Time;
with Ada.Streams;
with Ada.Streams.Stream_IO;
with Ada.Text_IO;
with Guikit.Shared_Bytes;
with Hostkit;
with Hostkit.Audio_Output;
with Hostkit.Host;
with Pdflib.Media;
with Pdflib.Testing.Writer;
with Viewer_Media;
with Viewer_Media.Preparing;
with Viewer_Players;
with Viewer_Sound;
separate (State_Checks)
--  Sound and video: PDF Sound samples converted to 16-bit PCM, WAV headers, media listed and made
--  ready from a generated PDF (a video with sound, a Sound annotation, a WAV clip, bytes neither
--  library reads, an external movie), the sound programs tried on each system, and the player
--  run against a fake sound program (tests/bin/fake_sound), so nothing is heard.
procedure Check_Media is
   package M renames Viewer_Media;
   package P renames Viewer_Players;
   package Ready_Of renames Viewer_Media.Preparing;
   use type Ada.Streams.Stream_Element_Offset;
   use type Ada.Streams.Stream_Element_Array;
   use type Ada.Streams.Stream_Element;
   use type Ada.Containers.Count_Type;
   use type M.Bytes_Access;
   use type P.Phase;
   use type Pdflib.Media.Media_Kind;
   Movie_File : constant String := Temp & "/media.pdf";
   Log : constant String := Temp & "/sound.log";
   Fake : constant String := D.Full_Name (Root & "tests/bin/fake_sound");

   function Text_Of (Data : M.Bytes) return String is ([for B of Data => Character'Val (B)]);

   --  The 16-bit sample at Index (from 1) of little-endian samples.
   function Sample (Data : M.Bytes; Index : Positive) return Integer is
      Low : constant Natural := Natural (Data (Data'First + Ada.Streams.Stream_Element_Offset (2 * (Index - 1))));
      High : constant Natural := Natural (Data (Data'First + Ada.Streams.Stream_Element_Offset (2 * Index - 1)));
      Value : constant Natural := High * 256 + Low;
   begin
      return (if Value >= 32_768 then Value - 65_536 else Value);
   end Sample;

   function File_Text (Path : String) return String is
      use Ada.Streams.Stream_IO;
      Input : File_Type;
   begin
      Open (Input, In_File, Path);
      declare
         Data : M.Bytes (1 .. Ada.Streams.Stream_Element_Offset (Size (Input)));
         Last : Ada.Streams.Stream_Element_Offset;
      begin
         Read (Input, Data, Last);
         Close (Input);
         return Text_Of (Data (1 .. Last));
      end;
   end File_Text;

   function Lines_Of (Path : String) return Natural is
      Input : Ada.Text_IO.File_Type;
      Count : Natural := 0;
   begin
      if not D.Exists (Path) then
         return 0;
      end if;
      Ada.Text_IO.Open (Input, Ada.Text_IO.In_File, Path);
      while not Ada.Text_IO.End_Of_File (Input) loop
         if Ada.Text_IO.Get_Line (Input)'Length > 0 then
            Count := Count + 1;
         end if;
      end loop;
      Ada.Text_IO.Close (Input);
      return Count;
   end Lines_Of;

   --  100 mono 16-bit samples of a ramp.
   function Ramp return M.Bytes is
      Result : M.Bytes (1 .. 200);
   begin
      for K in 0 .. 99 loop
         Result (Ada.Streams.Stream_Element_Offset (2 * K + 1)) := Ada.Streams.Stream_Element ((K * 300) mod 256);
         Result (Ada.Streams.Stream_Element_Offset (2 * K + 2)) := Ada.Streams.Stream_Element ((K * 300) / 256);
      end loop;
      return Result;
   end Ramp;

   procedure Check_Samples is
      Raw : constant M.Bytes := M.Sound_Samples ((Rate => 8_000, others => <>), [0, 128, 255]);
      Signed : constant M.Bytes :=
        M.Sound_Samples ((Rate => 8_000, Bits => 16, Channels => 2, Encoding => Pdflib.Media.Signed, others => <>),
                         [16#7F#, 16#FF#, 16#80#, 16#00#, 16#00#, 16#01#]);
      Nibbles : constant M.Bytes := M.Sound_Samples ((Rate => 8_000, Bits => 4, others => <>), [16#0F#]);
      Mu : constant M.Bytes :=
        M.Sound_Samples ((Rate => 8_000, Encoding => Pdflib.Media.Mu_Law, others => <>), [16#FF#, 16#00#]);
      A : constant M.Bytes :=
        M.Sound_Samples ((Rate => 8_000, Encoding => Pdflib.Media.A_Law, others => <>), [16#D5#, 16#55#]);
   begin
      Assert (Raw'Length = 6 and then Sample (Raw, 1) = -32_768 and then Sample (Raw, 2) = 0
              and then Sample (Raw, 3) = 32_512, "unsigned 8-bit samples");
      Assert (Signed'Length = 4 and then Sample (Signed, 1) = 32_767 and then Sample (Signed, 2) = -32_768,
              "signed 16-bit big-endian samples, a partial frame dropped");
      Assert (Nibbles'Length = 4 and then Sample (Nibbles, 1) = -32_768 and then Sample (Nibbles, 2) = 28_672,
              "4-bit samples, high bits first");
      Assert (Sample (Mu, 1) = 0 and then Sample (Mu, 2) = -32_124, "mu-law samples");
      Assert (Sample (A, 1) = 8 and then Sample (A, 2) = -8, "A-law samples");
   end Check_Samples;

   procedure Check_Wave is
      Wave : constant M.Bytes := M.Wave_File (Ramp, 8_000, 1);
   begin
      Assert (Wave'Length = 244 and then Text_Of (Wave (1 .. 4)) = "RIFF" and then Text_Of (Wave (9 .. 16)) = "WAVEfmt "
              and then Text_Of (Wave (37 .. 40)) = "data", "WAV chunks");
      Assert (Wave (5) = 236 and then Wave (23) = 1 and then Wave (25) = 16#40# and then Wave (26) = 16#1F#
              and then Wave (33) = 2 and then Wave (35) = 16 and then Wave (41) = 200 and then Wave (45 .. 244) = Ramp,
              "WAV sizes, rate, block and samples");
   end Check_Wave;

   procedure Check_Commands is
      Name : Unbounded_String;
      Arguments : Hostkit.String_Vectors.Vector;
   begin
      Viewer_Sound.Program := Null_Unbounded_String;
      Assert (Viewer_Sound.Command (Hostkit.Host.Linux, "-a.wav", 1, Name, Arguments) and then Name = "pw-play"
              and then Arguments.Length = 2 and then Arguments (1) = "--" and then Arguments (2) = "-a.wav",
              "pw-play first, the path after --");
      Assert (Viewer_Sound.Command (Hostkit.Host.Linux, "a.wav", 3, Name, Arguments) and then Name = "aplay"
              and then Arguments (1) = "-q" and then Arguments (2) = "a.wav", "aplay last");
      Assert (not Viewer_Sound.Command (Hostkit.Host.Linux, "a.wav", 4, Name, Arguments), "three Linux programs");
      Assert (Viewer_Sound.Command (Hostkit.Host.MacOS, "a.wav", 1, Name, Arguments) and then Name = "/usr/bin/afplay"
              and then not Viewer_Sound.Command (Hostkit.Host.MacOS, "a.wav", 2, Name, Arguments), "afplay on macOS");
      Assert (not Viewer_Sound.Command (Hostkit.Host.Windows, "a.wav", 1, Name, Arguments),
              "no program on Windows: Hostkit.Sound plays there");
   end Check_Commands;

   --  A page with a Screen annotation playing the AVI, a Sound annotation, a Screen annotation
   --  playing a WAV clip, one whose bytes neither library reads, and an external movie.
   function Document return String is
      W : Pdflib.Testing.Writer.Writer;
      Video : constant String := File_Text (Root & "tests/fixtures/media/avi_mjpeg_audio_32x16.avi");
      Clip : constant String := Text_Of (M.Wave_File (Ramp, 8_000, 1));
      function Screen (Number, Spec : Positive; Kind : String) return String is
        ("<< /Type /Annot /Subtype /Screen /Rect [10 10 110 70] /A << /S /Rendition /R << /S /MR /C << /S /MCD"
         & " /CT (" & Kind & ") /D" & Spec'Image & " 0 R >> >> >> /T (clip" & Number'Image & ") >>");
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Annots [4 0 R 5 0 R 6 0 R 7 0 R 15 0 R]"
                & " >>");
      W.Object (4, Screen (1, 8, "video/avi"));
      W.Object (5, "<< /Type /Annot /Subtype /Sound /Rect [0 0 20 20] /T (Beep) /Sound 10 0 R >>");
      W.Object (6, Screen (2, 11, "audio/wav"));
      W.Object (7, Screen (3, 13, "video/unknown"));
      W.Object (8, "<< /Type /Filespec /F (clip.avi) /EF << /F 9 0 R >> >>");
      W.Stream (9, "/Type /EmbeddedFile", Video);
      W.Stream (10, "/Type /Sound /R 8000 /C 1 /B 8 /E /Raw", [1 .. 800 => Character'Val (128)]);
      W.Object (11, "<< /Type /Filespec /F (clip.wav) /EF << /F 12 0 R >> >>");
      W.Stream (12, "/Type /EmbeddedFile", Clip);
      W.Object (13, "<< /Type /Filespec /F (clip.bin) /EF << /F 14 0 R >> >>");
      W.Stream (14, "/Type /EmbeddedFile", "neither video nor sound");
      W.Object (15, "<< /Type /Annot /Subtype /Movie /Rect [0 0 20 20] /Movie << /F (far.mov) >> >>");
      W.Classic_Xref ("<< /Size 16 /Root 1 0 R >>");
      return [for B of W.Bytes => Character'Val (B)];
   end Document;

   procedure Wait_For (Item : P.Player; Wanted : P.Phase; Seconds : Duration; Message : String) is
      Waited : Duration := 0.0;
   begin
      while P.State (Item) /= Wanted and then Waited < Seconds loop
         delay 0.01;
         Waited := Waited + 0.01;
      end loop;
      Assert (P.State (Item) = Wanted, Message & " (" & P.State (Item)'Image & ")");
   end Wait_For;

   procedure Check_Player (Video, Sound : in out M.Prepared) is
      Item : P.Player;
      Pixels : Guikit.Shared_Bytes.Bytes;
      Width, Height : Natural := 0;
      Waited : Duration := 0.0;
   begin
      Ada.Environment_Variables.Set ("FAKE_SOUND_LOG", Log);
      Viewer_Sound.Program := To_Unbounded_String (Fake);
      P.Start (Item, Video);
      Assert (Video.Video = null and then P.Has_Video (Item) and then P.Title (Item) = "clip.avi",
              "player took the video");
      while Width = 0 and then Waited < 5.0 loop
         delay 0.01;
         Waited := Waited + 0.01;
         P.Frame (Item, Pixels, Width, Height);
      end loop;
      Assert (Width > 0 and then Height > 0 and then Guikit.Shared_Bytes.Length (Pixels) = Width * Height * 4
              and then P.Serial (Item) > 0, "a frame drawn to RGBA");
      --  Pausing kills the sound program, so it is first given time to log that it started.
      Waited := 0.0;
      while Lines_Of (Log) < 1 and then Waited < 3.0 loop
         delay 0.01;
         Waited := Waited + 0.01;
      end loop;
      P.Toggle (Item);
      Wait_For (Item, P.Paused, 2.0, "paused");
      P.Toggle (Item);
      Wait_For (Item, P.Playing, 2.0, "resumed");
      Wait_For (Item, P.Ended, 10.0, "video ended");
      --  The sound program writes its line once it runs, which may be after the short video has ended.
      Waited := 0.0;
      while Lines_Of (Log) < 2 and then Waited < 3.0 loop
         delay 0.01;
         Waited := Waited + 0.01;
      end loop;
      Assert (P.Sound_Heard (Item) and then Lines_Of (Log) >= 2, "sound started, and again on resuming");
      P.Stop (Item);
      Assert (P.State (Item) = P.Idle, "stopped");
      P.Start (Item, Sound);
      Assert (not P.Has_Video (Item), "sound only");
      Wait_For (Item, P.Ended, 3.0, "sound ended");
      Assert (P.Position (Item) >= 0.09, "sound played for its length");
      P.Stop (Item);
      Viewer_Sound.Program := To_Unbounded_String (Temp & "/no-such-player");
   exception
      when others =>  --  AQ: audited exception boundary. A player left running would hold up the program's end.
         P.Stop (Item);
         raise;
   end Check_Player;

   procedure Check_Unheard (Sound : in out M.Prepared) is
      Item : P.Player;
   begin
      P.Start (Item, Sound);
      Wait_For (Item, P.Ended, 3.0, "silent sound ended");
      Assert (not P.Sound_Heard (Item), "no program took the sound");
      P.Stop (Item);
      Viewer_Sound.Program := Null_Unbounded_String;
   exception
      when others =>  --  AQ: audited exception boundary. A player left running would hold up the program's end.
         P.Stop (Item);
         raise;
   end Check_Unheard;

   --  The media fixture's list, read the way the document session reads it.
   function Listed_Media return M.Lists.Vector is
      Doc : Pdflib.Documents.Document;
      Opened : Pdflib.Status;
      Listed : M.Lists.Vector;
      Partial : Boolean;
   begin
      Pdflib.Documents.Open_File (Doc, Movie_File, Pdflib.Limits.Default_Profile, Opened);
      Assert (Opened = Pdflib.Success, "media fixture read");
      M.Read (Doc, null, Listed, Partial);
      Doc.Close;
      Assert (not Partial and then Listed.Length = 5, "five media listed");
      return Listed;
   end Listed_Media;

   --  Garbage bytes, an external movie and another file's fingerprint are refused.
   procedure Check_Refused (Listed : M.Lists.Vector; Digest : Viewer_Sessions.Fingerprint) is
      Again : M.Prepared;
   begin
      Assert (Ready_Of.Prepare (Movie_File, Digest, False, Listed (4), Again) = Refused,
              "unreadable bytes refused");
      M.Release (Again);
      Assert (Ready_Of.Prepare (Movie_File, Digest, False, Listed (5), Again) = Refused,
              "external movie refused");
      M.Release (Again);
      Assert (Ready_Of.Prepare (Movie_File, Inspect (Original).Digest, False, Listed (2), Again) = Refused,
              "another file's fingerprint refused");
      M.Release (Again);
   end Check_Refused;

   procedure Check_Files is
      Before : Snapshot;
      Listed : M.Lists.Vector;
      Video, Sound, Clip : M.Prepared;
   begin
      Assert (F.Write (Movie_File, Document), "media fixture");
      Before := Inspect (Movie_File);
      Listed := Listed_Media;
      Assert (Listed (2).Kind = Pdflib.Media.Sound and then Listed (5).Kind = Pdflib.Media.Movie
              and then not Listed (5).Embedded and then Listed (5).Location = "far.mov", "media kinds");
      Assert (Ready_Of.Prepare (Movie_File, Before.Digest, False, Listed (1), Video) = Ready
              and then Video.Video /= null and then Video.Wave /= null and then Video.Rate > 0
              and then Video.Channels > 0,
              "video with its sound made ready");
      Assert (Ready_Of.Prepare (Movie_File, Before.Digest, False, Listed (2), Sound) = Ready and then Sound.Video = null
              and then Sound.Wave'Length = 44 + 1_600 and then Sound.Rate = 8_000 and then Sound.Channels = 1,
              "Sound annotation made ready");
      Assert (Ready_Of.Prepare (Movie_File, Before.Digest, False, Listed (3), Clip) = Ready and then Clip.Video = null
              and then Clip.Wave /= null and then Clip.Wave (45 .. Clip.Wave'Last) = Ramp, "WAV clip decoded");
      M.Release (Clip);
      Check_Refused (Listed, Before.Digest);
      Check_Player (Video, Sound);
      Assert (Ready_Of.Prepare (Movie_File, Before.Digest, False, Listed (2), Sound) = Ready, "Sound annotation again");
      Check_Unheard (Sound);
      Assert (Inspect (Movie_File).Digest = Before.Digest, "the document is not written");
   end Check_Files;
   --  The fixture video, with Seconds of silence as its sound: nothing is heard.
   function Silent_Video (Seconds : Duration) return M.Prepared is
      use Ada.Streams.Stream_IO;
      Input : File_Type;
      Last : Ada.Streams.Stream_Element_Offset;
      Rate : constant := 11_025;
   begin
      return Result : M.Prepared do
         Open (Input, In_File, Root & "tests/fixtures/media/avi_mjpeg_audio_32x16.avi");
         Result.Video := new M.Bytes (1 .. Ada.Streams.Stream_Element_Offset (Size (Input)));
         Read (Input, Result.Video.all, Last);
         Close (Input);
         Result.Wave := new M.Bytes'
           (M.Wave_File ([1 .. Ada.Streams.Stream_Element_Offset (2 * Natural (Seconds * Rate)) => 0], Rate, 1));
         Result.Rate := Rate;
         Result.Channels := 1;
         Result.Title := To_Unbounded_String ("silence.avi");
      end return;
   end Silent_Video;

   --  Played through the system's sound output where it has one: the picture follows the sound heard,
   --  a pause and a resume carry on from where hearing stopped, and a sound alone ends when its last
   --  sample is heard. Without an output, the player falls back to the sound programs.
   procedure Check_Output is
      --  Whether the system's sound output opens here: not on a machine with no sound server.
      function Output_Opens return Boolean is
         use type Hostkit.Audio_Output.Outcome;
         Probe : Hostkit.Audio_Output.Device;
         Result : Hostkit.Audio_Output.Outcome;
         Reason : Unbounded_String;
      begin
         Hostkit.Audio_Output.Open (Probe, 11_025, 1, "pdf_viewer_tests", Result, Reason);
         Hostkit.Audio_Output.Close (Probe);
         return Result = Hostkit.Audio_Output.Done;
      end Output_Opens;

      --  The sound output takes the sound, not a program, and hearing runs from the start point to the end.
      procedure Check_Heard (Wave : M.Bytes_Access) is
         Sound : Viewer_Sound.Playing;
         Last : Duration := 0.1;
      begin
         Assert (Viewer_Sound.Start (Sound, Wave, 11_025, 1, 0.1) and then Viewer_Sound.Through_Output (Sound),
                 "the sound went to a program while the sound output opens");
         for Step in 1 .. 300 loop
            Viewer_Sound.Feed (Sound);
            Assert (Viewer_Sound.Heard (Sound) >= Last and then Viewer_Sound.Heard (Sound) <= 0.31,
                    "hearing went back or past the end");
            Last := Viewer_Sound.Heard (Sound);
            exit when Viewer_Sound.Finished (Sound);
            delay 0.01;
         end loop;
         Assert (Viewer_Sound.Finished (Sound) and then Viewer_Sound.Heard (Sound) >= 0.29,
                 "the sound did not finish at its end");
         Viewer_Sound.Stop (Sound);
      end Check_Heard;

      Item : P.Player;
      Video : M.Prepared := Silent_Video (0.4);
      Sound : M.Prepared := Silent_Video (0.3);
      Pixels : Guikit.Shared_Bytes.Bytes;
      Width, Height : Natural := 0;
      Paused_At : Duration;
   begin
      Viewer_Sound.Program := Null_Unbounded_String;
      M.Free (Sound.Video);
      if not Output_Opens then
         M.Release (Video);
         M.Release (Sound);
         return;
      end if;
      Check_Heard (Sound.Wave);
      P.Start (Item, Video);
      Wait_For (Item, P.Playing, 2.0, "output playing");
      delay 0.15;
      P.Frame (Item, Pixels, Width, Height);
      Assert (Width > 0 and then P.Position (Item) > 0.0 and then P.Position (Item) < 0.4,
              "a frame drawn while the sound is heard");
      P.Toggle (Item);
      Wait_For (Item, P.Paused, 2.0, "paused on the output");
      Paused_At := P.Position (Item);
      delay 0.1;
      Assert (P.Position (Item) = Paused_At, "hearing went on while paused");
      P.Toggle (Item);
      Wait_For (Item, P.Playing, 2.0, "resumed on the output");
      Assert (P.Position (Item) >= Paused_At, "resuming went back");
      Wait_For (Item, P.Ended, 5.0, "video ended on the output");
      P.Stop (Item);
      declare
         use type Ada.Real_Time.Time;
         Begun : constant Ada.Real_Time.Time := Ada.Real_Time.Clock;
      begin
         P.Start (Item, Sound);
         Wait_For (Item, P.Ended, 5.0, "sound ended on the output");
         Assert (Ada.Real_Time.To_Duration (Ada.Real_Time.Clock - Begun) >= 0.28 and then P.Position (Item) >= 0.29,
                 "the sound ended before its last sample was heard");
      end;
      P.Stop (Item);
   exception
      when others =>  --  AQ: audited exception boundary. A player left running would hold up the program's end.
         P.Stop (Item);
         raise;
   end Check_Output;
begin
   Check_Samples;
   Check_Wave;
   Check_Commands;
   Check_Files;
   Check_Output;
end Check_Media;
