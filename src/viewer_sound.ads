with Ada.Strings.Unbounded;
with Hostkit;
with Hostkit.Host;
with Viewer_Media;
private with Hostkit.Spawn;

--  Play a sound with the system's sound program where the system has no sound output that
--  audiolib can use, or a test names its own program: pw-play, paplay or aplay on Linux, afplay
--  on macOS. Windows has no sound program to start without a shell, so there the file goes
--  to its sound service through Hostkit.Sound. The sound is written to a private temporary
--  file that is deleted when it stops.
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
   --  @param Wave A 16-bit PCM WAV file, as Viewer_Media.Wave_File writes it.
   --  @param Rate Its frames per second.
   --  @param Channels Its channels.
   --  @param From Seconds into the sound to start at.
   --  @return Whether a program or the system's service took the sound.
   function Start
     (Item : in out Playing; Wave : Viewer_Media.Bytes; Rate, Channels : Positive; From : Duration) return Boolean;

   --  Stop the sound and delete its file.
   --  @param Item The sound.
   procedure Stop (Item : in out Playing);

private

   type Playing is limited record
      Child : Hostkit.Spawn.Process_Handle;
      Running : Boolean := False;
      Folder : Ada.Strings.Unbounded.Unbounded_String;
   end record;

end Viewer_Sound;
