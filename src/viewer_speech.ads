with Ada.Strings.Unbounded;
with Hostkit;
with Hostkit.Host;
--  Read text aloud with the system's speech program: spd-say on Linux and
--  say on macOS. Windows has no speech program to start without a shell, so
--  there the text goes to its speech service through Hostkit.Speech.
package Viewer_Speech is
   --  Most UTF-8 bytes handed to the speech program at once.
   Most_Bytes : constant := 16_000;
   --  The text cut to at most Limit bytes without splitting a character.
   --  @param Text UTF-8 text.
   --  @param Limit Most bytes kept.
   --  @return A prefix of Text.
   function Shorten (Text : String; Limit : Natural) return String;
   --  The program and arguments that speak a text. Arguments go to the
   --  system as a vector, so the text is never read as options or code.
   --  Windows has no program: Speak hands it to Hostkit.Speech there.
   --  @param Host The system.
   --  @param Text UTF-8 text.
   --  @param Program Program to start.
   --  @param Arguments Its arguments.
   --  @return False when the system has no speech program.
   function Command
     (Host : Hostkit.Host.Kind; Text : String; Program : out Ada.Strings.Unbounded.Unbounded_String;
      Arguments : out Hostkit.String_Vectors.Vector) return Boolean;
   --  Start speaking a text on this system.
   --  @param Text UTF-8 text.
   --  @return Whether the speech program started.
   function Speak (Text : String) return Boolean;
   --  Stop speaking.
   procedure Stop;
end Viewer_Speech;
