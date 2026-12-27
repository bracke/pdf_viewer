with Ada.Strings.Unbounded;
with Hostkit;
with Hostkit.Host;
with Viewer_Media;
private with Hostkit.Audio_Output;
private with Hostkit.Spawn;

--  Play a sound. The system's sound output, through Hostkit.Audio_Output, is used first: the
--  samples are fed to it a little at a time from Feed, and Heard says how far the listener has
--  got, so a picture can follow the sound. Where there is no such output, or Program names a
--  test's stand-in, the sound goes to the system's sound program instead: pw-play, paplay or
--  aplay on Linux, afplay on macOS, or on Windows its sound service through Hostkit.Sound, from a
--  private temporary file that is deleted when it stops; how far that has got cannot be told.
package Viewer_Sound is

   --  A program that plays sound files instead of the system's, for tests: started with the
   --  file as its only argument. Empty means the system's.
   Program : Ada.Strings.Unbounded.Unbounded_String;

   --  The programs, and their arguments, tried in order to play a file on a system.
   --  @param Host The system.
   --  @param Path The WAV file.
   --  @param Choice Which program, from 1.
   --  @param Name The program.
   --  @param Arguments Its arguments; the path goes as a vector element, never read as options or code.
   --  @return False when the system has no Choice-th program.
   function Command
     (Host : Hostkit.Host.Kind; Path : String; Choice : Positive; Name : out Ada.Strings.Unbounded.Unbounded_String;
      Arguments : out Hostkit.String_Vectors.Vector) return Boolean;

   --  A sound being played.
   type Playing is limited private;

   --  Start playing a WAV file's samples from a point in time, stopping what Item played.
   --  @param Item The sound.
   --  @param Wave A 16-bit PCM WAV file, as Viewer_Media.Wave_File writes it; it must stay until Stop.
   --  @param Rate Its frames per second.
   --  @param Channels Its channels.
   --  @param From Seconds into the sound to start at.
   --  @return Whether the sound output, a program or the system's service took the sound.
   function Start
     (Item : in out Playing; Wave : not null Viewer_Media.Bytes_Access; Rate, Channels : Positive; From : Duration)
      return Boolean;

   --  Keep the sound output a tenth of a second ahead; call it often from the playing task. Nothing for a program.
   --  @param Item The sound.
   procedure Feed (Item : in out Playing);

   --  Whether the sound output plays the sound, so that Heard tells how far it has got.
   --  @param Item The sound.
   --  @return True while the sound output plays it.
   function Through_Output (Item : Playing) return Boolean;

   --  How far into the sound the listener has got, when the sound output plays it.
   --  @param Item The sound.
   --  @return Seconds from the start of the sound; From until the output has played anything.
   function Heard (Item : Playing) return Duration
     with Pre => Through_Output (Item);

   --  Whether the sound output has played the whole sound; once all was fed and less than a twentieth of a
   --  second is left to hear, this waits for that.
   --  @param Item The sound.
   --  @return True once every sample has been heard.
   function Finished (Item : in out Playing) return Boolean
     with Pre => Through_Output (Item);

   --  Stop the sound and delete its file.
   --  @param Item The sound.
   procedure Stop (Item : in out Playing);

private

   type Playing is limited record
      Child : Hostkit.Spawn.Process_Handle;
      Running : Boolean := False;
      Folder : Ada.Strings.Unbounded.Unbounded_String;
      --  The sound output, the samples it plays, the next byte to feed, and the frame it started at.
      Output : Hostkit.Audio_Output.Device;
      Live : Boolean := False;
      Wave : Viewer_Media.Bytes_Access;
      Rate : Positive := 8_000;
      Channels : Positive := 1;
      Cursor : Natural := 0;
      First_Frame : Natural := 0;
      Drained : Boolean := False;
   end record;

end Viewer_Sound;
