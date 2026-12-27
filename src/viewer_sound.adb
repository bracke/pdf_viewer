with Ada.Streams;
with Ada.Streams.Stream_IO;
with Hostkit.Fs;
with Hostkit.Sound;
with Hostkit.Spawn.Supervision;

package body Viewer_Sound is
   use Ada.Strings.Unbounded;
   use type Ada.Streams.Stream_Element_Offset;
   use type Hostkit.Host.Kind;

   function Command
     (Host : Hostkit.Host.Kind; Path : String; Choice : Positive; Name : out Unbounded_String;
      Arguments : out Hostkit.String_Vectors.Vector) return Boolean
   is
      Linux : constant array (1 .. 3) of String (1 .. 7) := ["pw-play", "paplay ", "aplay  "];
   begin
      Arguments.Clear;
      Name := Null_Unbounded_String;
      if Length (Program) > 0 then
         if Choice > 1 then
            return False;
         end if;
         Name := Program;
      else
         case Host is
            when Hostkit.Host.Linux =>
               if Choice > Linux'Last then
                  return False;
               end if;
               Name := Trim (To_Unbounded_String (Linux (Choice)), Ada.Strings.Right);
               if Choice = 3 then
                  Arguments.Append (To_Unbounded_String ("-q"));
               end if;
            when Hostkit.Host.MacOS =>
               if Choice > 1 then
                  return False;
               end if;
               Name := To_Unbounded_String ("/usr/bin/afplay");
            when Hostkit.Host.Windows | Hostkit.Host.Unsupported =>
               return False;
         end case;
         --  The path is never read as an option: the programs end options at "--", aplay
         --  and afplay take a path that does not start with "-" as one.
         if Choice /= 3 and then Host = Hostkit.Host.Linux then
            Arguments.Append (To_Unbounded_String ("--"));
         end if;
      end if;
      Arguments.Append (To_Unbounded_String (Path));
      return True;
   end Command;

   --  How many bytes a stretch of time is, in whole frames.
   function Bytes_Of (Item : Playing; Span : Duration) return Natural is
     (Natural (Long_Float (Span) * Long_Float (Item.Rate)) * Item.Channels * 2);

   procedure Feed (Item : in out Playing) is
      use type Hostkit.Audio_Output.Frame_Count;
      Result : Hostkit.Audio_Output.Outcome;
      Reason : Unbounded_String;
      Last : Natural;
   begin
      if not Item.Live or else Item.Drained then
         return;
      end if;
      Last := Item.Wave'Length - 44;
      --  A fiftieth of a second at a time while less than a tenth waits to be heard.
      while Item.Cursor < Last
        and then Hostkit.Audio_Output.Written (Item.Output) - Hostkit.Audio_Output.Played (Item.Output)
          < Hostkit.Audio_Output.Frame_Count (Item.Rate / 10)
      loop
         declare
            Count : constant Natural := Natural'Min (Last - Item.Cursor, Bytes_Of (Item, 0.02));
            From : constant Ada.Streams.Stream_Element_Offset :=
              Item.Wave'First + 44 + Ada.Streams.Stream_Element_Offset (Item.Cursor);
         begin
            Hostkit.Audio_Output.Write
              (Item.Output, Item.Wave (From .. From + Ada.Streams.Stream_Element_Offset (Count) - 1), Result, Reason);
            exit when Count = 0 or else Hostkit.Audio_Output."/=" (Result, Hostkit.Audio_Output.Done);
            Item.Cursor := Item.Cursor + Count;
         end;
      end loop;
   end Feed;

   function Through_Output (Item : Playing) return Boolean is (Item.Live);

   function Heard (Item : Playing) return Duration is
     (Duration (Long_Float (Item.First_Frame + Natural (Hostkit.Audio_Output.Played (Item.Output)))
                / Long_Float (Item.Rate)));

   function Finished (Item : in out Playing) return Boolean is
      use type Hostkit.Audio_Output.Frame_Count;
      Result : Hostkit.Audio_Output.Outcome;
   begin
      --  All fed and less than a twentieth of a second left to hear: wait for that and the device's own
      --  delay, so a picture is never held up for longer.
      if not Item.Drained and then Item.Cursor >= Item.Wave'Length - 44
        and then Hostkit.Audio_Output.Written (Item.Output) - Hostkit.Audio_Output.Played (Item.Output)
          <= Hostkit.Audio_Output.Frame_Count (Item.Rate / 20)
      then
         Hostkit.Audio_Output.Drain (Item.Output, Result);
         Item.Drained := True;
      end if;
      return Item.Drained;
   end Finished;

   procedure Stop (Item : in out Playing) is
      Status : Hostkit.Spawn.Status;
      --  Nothing is left to do when stopping fails: the program just runs out.
      Stopped, Ended : Boolean;
      pragma Unreferenced (Stopped, Ended);
      Removed : Hostkit.Fs.Delete_Tree_Outcome;
      pragma Unreferenced (Removed);
   begin
      if Item.Live then
         Hostkit.Audio_Output.Close (Item.Output);
         Item.Live := False;
         Item.Drained := False;
      end if;
      if Item.Running then
         if Hostkit.Host.Current = Hostkit.Host.Windows and then Length (Program) = 0 then
            Hostkit.Sound.Stop;
         else
            Stopped := Hostkit.Spawn.Supervision.Stop_Now (Item.Child);
            Ended := Hostkit.Spawn.Wait (Item.Child, Hostkit.Spawn.Wait_Block, Status);
            Hostkit.Spawn.Release (Item.Child);
         end if;
         Item.Running := False;
      end if;
      if Length (Item.Folder) > 0 then
         --  A file left behind is in the private temporary folder, which the system clears.
         Removed := Hostkit.Fs.Delete_Tree_No_Follow (To_String (Item.Folder));
         Item.Folder := Null_Unbounded_String;
      end if;
   end Stop;

   --  Writes the samples from frame First on as a WAV file at Path.
   function Write (Path : String; Wave : Viewer_Media.Bytes; Rate, Channels : Positive; From : Duration)
      return Boolean
   is
      use Ada.Streams.Stream_IO;
      Block : constant Ada.Streams.Stream_Element_Offset := Ada.Streams.Stream_Element_Offset (Channels) * 2;
      Total : constant Ada.Streams.Stream_Element_Offset := (Wave'Length - 44) / Block;
      First : constant Ada.Streams.Stream_Element_Offset :=
        Ada.Streams.Stream_Element_Offset'Min
          (Total, Ada.Streams.Stream_Element_Offset (Long_Float (From) * Long_Float (Rate)));
      Data_First : constant Ada.Streams.Stream_Element_Offset := Wave'First + 44 + First * Block;
      Data_Last : constant Ada.Streams.Stream_Element_Offset := Wave'First + 44 + Total * Block - 1;
      Output : File_Type;
   begin
      if Wave'Length < 44 then
         return False;
      end if;
      Create (Output, Out_File, Path);
      declare
         Size : constant Natural := Natural (Data_Last - Data_First + 1);
         Header : Viewer_Media.Bytes := Viewer_Media.Wave_File (Viewer_Media.Bytes'(1 .. 0 => 0), Rate, Channels);
         function Field (Value : Natural) return Viewer_Media.Bytes is
           ([for K in 0 .. 3 => Ada.Streams.Stream_Element ((Value / 256 ** Natural (K)) mod 256)]);
      begin
         Header (5 .. 8) := Field (36 + Size);
         Header (41 .. 44) := Field (Size);
         Write (Output, Header);
      end;
      Write (Output, Wave (Data_First .. Data_Last));
      Close (Output);
      return True;
   exception
      when others =>  --  AQ: audited exception boundary. A file that cannot be written means no sound, never a crash.
         if Is_Open (Output) then
            Close (Output);
         end if;
         return False;
   end Write;

   --  Opens the sound output for the samples from From on; False where there is none.
   function Start_Output
     (Item : in out Playing; Wave : not null Viewer_Media.Bytes_Access; Rate, Channels : Positive; From : Duration)
      return Boolean
   is
      Result : Hostkit.Audio_Output.Outcome;
      Reason : Unbounded_String;
      Frames : constant Natural := (Wave'Length - 44) / (Channels * 2);
   begin
      if Length (Program) > 0 or else Wave'Length < 44 or else Rate not in Hostkit.Audio_Output.Sample_Rate
        or else Channels > Hostkit.Audio_Output.Most_Channels or else not Hostkit.Audio_Output.Is_Supported
      then
         return False;
      end if;
      Hostkit.Audio_Output.Open (Item.Output, Rate, Channels, "PDF Viewer", Result, Reason);
      if Hostkit.Audio_Output."/=" (Result, Hostkit.Audio_Output.Done) then
         return False;
      end if;
      Item.Live := True;
      Item.Drained := False;
      Item.Wave := Wave;
      Item.Rate := Rate;
      Item.Channels := Channels;
      Item.First_Frame := Natural'Min (Frames, Natural (Long_Float (From) * Long_Float (Rate)));
      Item.Cursor := Item.First_Frame * Channels * 2;
      Feed (Item);
      return True;
   end Start_Output;

   function Start
     (Item : in out Playing; Wave : not null Viewer_Media.Bytes_Access; Rate, Channels : Positive; From : Duration)
      return Boolean
   is
      Name : Unbounded_String;
      Arguments : Hostkit.String_Vectors.Vector;
      Options : Hostkit.Spawn.Options;
   begin
      Stop (Item);
      if Start_Output (Item, Wave, Rate, Channels, From) then
         return True;
      end if;
      Item.Folder := To_Unbounded_String (Hostkit.Fs.Create_Temporary_Directory ("pdf-viewer-sound"));
      if Length (Item.Folder) = 0 then
         return False;
      end if;
      declare
         Path : constant String := To_String (Item.Folder) & "/sound.wav";
      begin
         if not Write (Path, Wave.all, Rate, Channels, From) then
            Stop (Item);
            return False;
         end if;
         if Hostkit.Host.Current = Hostkit.Host.Windows and then Length (Program) = 0 then
            Item.Running := Hostkit.Sound.Play (Path);
         else
            for Choice in Positive loop
               exit when not Command (Hostkit.Host.Current, Path, Choice, Name, Arguments);
               case Hostkit.Spawn.Start (To_String (Name), Arguments, Options, Item.Child) is
                  when Hostkit.Spawn.Spawn_Ok =>
                     Item.Running := True;
                     exit;
                  when others =>
                     null;
               end case;
            end loop;
         end if;
      end;
      if not Item.Running then
         Stop (Item);
      end if;
      return Item.Running;
   end Start;

end Viewer_Sound;
