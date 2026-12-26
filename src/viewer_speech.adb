with Hostkit.Process;
with Hostkit.Speech;
package body Viewer_Speech is
   use Ada.Strings.Unbounded;
   use type Hostkit.Host.Kind;

   function Shorten (Text : String; Limit : Natural) return String is
      Last : Integer := Text'First + Natural'Min (Limit, Text'Length) - 1;
   begin
      if Text'Length <= Limit then
         return Text;
      end if;
      --  Step back over the continuation bytes of a character cut in two.
      while Last >= Text'First and then Character'Pos (Text (Last + 1)) in 16#80# .. 16#BF# loop
         Last := Last - 1;
      end loop;
      return Text (Text'First .. Last);
   end Shorten;

   function Command
     (Host : Hostkit.Host.Kind; Text : String; Program : out Unbounded_String;
      Arguments : out Hostkit.String_Vectors.Vector) return Boolean
   is
   begin
      Arguments.Clear;
      case Host is
         when Hostkit.Host.Linux | Hostkit.Host.MacOS =>
            Program := To_Unbounded_String (if Host = Hostkit.Host.Linux then "spd-say" else "/usr/bin/say");
            Arguments.Append (To_Unbounded_String ("--"));
            Arguments.Append (To_Unbounded_String (Shorten (Text, Most_Bytes)));
         when Hostkit.Host.Windows | Hostkit.Host.Unsupported =>
            Program := Null_Unbounded_String;
            return False;
      end case;
      return True;
   end Command;

   function Speak (Text : String) return Boolean is
      Program : Unbounded_String;
      Arguments : Hostkit.String_Vectors.Vector;
   begin
      if Hostkit.Host.Current = Hostkit.Host.Windows then
         return Hostkit.Speech.Speak (Shorten (Text, Most_Bytes));
      end if;
      return Command (Hostkit.Host.Current, Text, Program, Arguments)
        and then Hostkit.Process.Launch (To_String (Program), Arguments);
   end Speak;

   procedure Stop is
      Arguments : Hostkit.String_Vectors.Vector;
      --  Nothing is left to do when stopping fails: the speech just runs out.
      Started : Boolean;
      pragma Unreferenced (Started);
   begin
      case Hostkit.Host.Current is
         when Hostkit.Host.Linux =>
            Arguments.Append (To_Unbounded_String ("-C"));
            Started := Hostkit.Process.Launch ("spd-say", Arguments);
         when Hostkit.Host.MacOS =>
            Arguments.Append (To_Unbounded_String ("say"));
            Started := Hostkit.Process.Launch ("/usr/bin/killall", Arguments);
         when Hostkit.Host.Windows =>
            Hostkit.Speech.Stop;
            Started := True;
         when Hostkit.Host.Unsupported =>
            Started := True;
      end case;
   end Stop;
end Viewer_Speech;
