with Ada.Containers;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Streams;
with Hostkit.Image_Clipboard;
with Hostkit.Private_Paths;
with Hostkit.Process;
with Imagelib.Encoding;
with Guikit.Shared_Bytes;
with Viewer_Files;
package body Viewer_Snapshots is
   use Ada.Strings.Unbounded;
   use Guikit.Draw;
   use type Hostkit.Host.Kind;
   use type Ada.Streams.Stream_Element_Offset;

   function Compose (Images : Image_Quad_Vectors.Vector; Region : Image_Rectangle) return Imagelib.Image is
      Result : Imagelib.Image := (Region.Width, Region.Height, others => <>);
      function Meet (A, B : Image_Rectangle) return Image_Rectangle is
         L : constant Integer := Integer'Max (A.X, B.X);
         T : constant Integer := Integer'Max (A.Y, B.Y);
         R : constant Integer := Integer'Min (A.X + A.Width, B.X + B.Width);
         D : constant Integer := Integer'Min (A.Y + A.Height, B.Y + B.Height);
      begin
         return (if R <= L or else D <= T then (others => <>) else (L, T, R - L, D - T));
      end Meet;
      procedure Paint (Q : Image_Quad) is
         Area : constant Image_Rectangle := Meet (Region, Meet (Q.Clip, Q.Destination));
         D : constant Image_Rectangle := Q.Destination;
      begin
         for Y in Area.Y .. Area.Y + Area.Height - 1 loop
            for X in Area.X .. Area.X + Area.Width - 1 loop
               declare
                  SX : constant Natural := Natural'Min (Q.Width - 1, (X - D.X) * Q.Width / D.Width);
                  SY : constant Natural := Natural'Min (Q.Height - 1, (Y - D.Y) * Q.Height / D.Height);
                  From : constant Positive := (SY * Q.Width + SX) * 4 + 1;
                  To : constant Natural := ((Y - Region.Y) * Region.Width + (X - Region.X)) * 4;
                  Alpha : constant Natural := Natural (Guikit.Shared_Bytes.Element (Q.Pixels, From + 3));
               begin
                  for C in 0 .. 2 loop
                     Result.Pixels (To + C) := Ada.Streams.Stream_Element
                       ((Natural (Guikit.Shared_Bytes.Element (Q.Pixels, From + C)) * Alpha
                         + Natural (Result.Pixels.Element (To + C)) * (255 - Alpha) + 127) / 255);
                  end loop;
               end;
            end loop;
         end loop;
      end Paint;
   begin
      Result.Pixels.Append (255, Ada.Containers.Count_Type (Region.Width * Region.Height * 4));
      for Q of Images loop
         if Q.Destination.Width > 0 and then Q.Destination.Height > 0
           and then Guikit.Shared_Bytes.Length (Q.Pixels) >= Q.Width * Q.Height * 4
         then
            Paint (Q);
         end if;
      end loop;
      return Result;
   end Compose;

   function Command
     (Host : Hostkit.Host.Kind; Wayland, X11 : Boolean; Path : String;
      Program : out Unbounded_String; Arguments : out Hostkit.String_Vectors.Vector;
      From_Input : out Boolean) return Boolean
   is
      procedure Add (Value : String) is
      begin
         Arguments.Append (To_Unbounded_String (Value));
      end Add;
      Left_Guillemet : constant String := Character'Val (16#C2#) & Character'Val (16#AB#);
      Right_Guillemet : constant String := Character'Val (16#C2#) & Character'Val (16#BB#);
   begin
      Arguments.Clear;
      From_Input := False;
      Program := Null_Unbounded_String;
      if Host = Hostkit.Host.Linux and then Wayland then
         Program := To_Unbounded_String ("wl-copy");
         Add ("--type");
         Add ("image/png");
         From_Input := True;
      elsif Host = Hostkit.Host.Linux and then X11 then
         Program := To_Unbounded_String ("xclip");
         Add ("-selection");
         Add ("clipboard");
         Add ("-t");
         Add ("image/png");
         Add ("-i");
         Add (Path);
      elsif Host = Hostkit.Host.MacOS then
         --  The path is the script's argument, never part of its text.
         Program := To_Unbounded_String ("/usr/bin/osascript");
         Add ("-e");
         Add ("on run argv");
         Add ("-e");
         Add ("set the clipboard to (read (POSIX file (item 1 of argv)) as " & Left_Guillemet & "class PNGf"
              & Right_Guillemet & ")");
         Add ("-e");
         Add ("end run");
         Add (Path);
      else
         return False;
      end if;
      return True;
   end Command;

   protected Status is
      procedure Claim (Taken : out Boolean);
      procedure Finish (Outcome : State);
      procedure Take (Outcome : out State);
   private
      Current : State := Idle;
   end Status;

   protected body Status is
      procedure Claim (Taken : out Boolean) is
      begin
         Taken := Current /= Busy;
         if Taken then
            Current := Busy;
         end if;
      end Claim;

      procedure Finish (Outcome : State) is
      begin
         Current := Outcome;
      end Finish;

      procedure Take (Outcome : out State) is
      begin
         Outcome := Current;
         if Current /= Busy then
            Current := Idle;
         end if;
      end Take;
   end Status;

   --  Put the picture on Windows' clipboard, as a bitmap with its PNG beside it.
   function Deliver_Windows (Picture : Imagelib.Image; Data : Imagelib.Byte_Array) return State is
      Pixels : Imagelib.Byte_Array (1 .. Ada.Streams.Stream_Element_Offset (Picture.Pixels.Length));
   begin
      if Picture.Width = 0 or else Picture.Height = 0 then
         return Failed;
      end if;
      for I in Pixels'Range loop
         Pixels (I) := Picture.Pixels (Natural (I - 1));
      end loop;
      return (if Hostkit.Image_Clipboard.Put (Picture.Width, Picture.Height, Pixels, Data) then Copied else Failed);
   end Deliver_Windows;

   --  Write the PNG to a private file and hand it to the clipboard program.
   function Deliver_PNG (Data : Imagelib.Byte_Array) return State is
      Folder : constant String := Viewer_Files.Directory;
      Path : constant String := Folder & "/clipboard-" & Viewer_Files.Random_ID & ".png";
      Program : Unbounded_String;
      Arguments : Hostkit.String_Vectors.Vector;
      From_Input : Boolean;
      Text : String (1 .. Data'Length);
      Result : State := Failed;
   begin
      if not Command (Hostkit.Host.Current, Ada.Environment_Variables.Value ("WAYLAND_DISPLAY", "") /= "",
                      Ada.Environment_Variables.Value ("DISPLAY", "") /= "", Path, Program, Arguments, From_Input)
      then
         return Unsupported;
      elsif Folder = "" or else not Hostkit.Private_Paths.Ensure_Directory (Folder) then
         return Failed;
      end if;
      for I in Text'Range loop
         Text (I) := Character'Val (Data (Data'First + Ada.Streams.Stream_Element_Offset (I - 1)));
      end loop;
      if Viewer_Files.Write (Path, Text) then
         declare
            Outcome : constant Hostkit.Process.Process_Outcome :=
              Hostkit.Process.Run_Captured (To_String (Program), Arguments,
                                            Stdin_Path => (if From_Input then Path else ""), Timeout_Ms => 10_000);
         begin
            Result := (if Outcome.Started and then not Outcome.Timed_Out and then Outcome.Exit_Status = 0
                       then Copied else Failed);
         end;
      end if;
      if Ada.Directories.Exists (Path) then
         Ada.Directories.Delete_File (Path);
      end if;
      return Result;
   end Deliver_PNG;

   task Worker is
      entry Copy (Picture : Imagelib.Image; Deliver : Boolean);
   end Worker;

   task body Worker is
      Image : Imagelib.Image;
      Send : Boolean := False;
   begin
      loop
         select
            accept Copy (Picture : Imagelib.Image; Deliver : Boolean) do
               Image := Picture;
               Send := Deliver;
            end Copy;
         or
            terminate;
         end select;
         begin
            declare
               Data : constant Imagelib.Byte_Array := Imagelib.Encoding.To_PNG (Image);
            begin
               Status.Finish (if not Send then Copied
                              elsif Hostkit.Host.Current = Hostkit.Host.Windows then Deliver_Windows (Image, Data)
                              else Deliver_PNG (Data));
            end;
         exception
            when others =>  --  AQ: audited exception boundary. A failed copy must not end the worker.
               Status.Finish (Failed);
         end;
         Image := (others => <>);
      end loop;
   end Worker;

   procedure Start (Picture : Imagelib.Image; Deliver : Boolean) is
      Taken : Boolean;
   begin
      Status.Claim (Taken);
      if Taken then
         Worker.Copy (Picture, Deliver);
      end if;
   end Start;

   function Poll return State is
      Outcome : State;
   begin
      Status.Take (Outcome);
      return Outcome;
   end Poll;
end Viewer_Snapshots;
