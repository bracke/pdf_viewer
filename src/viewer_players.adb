with Ada.Containers;
with Audiolib;
with Audiolib.Playback;
with Ada.Real_Time;
with Ada.Streams;
with Ada.Unchecked_Deallocation;
with Interfaces;
with Videolib;
with Videolib.Frames;
with Videolib.Players;
with Videolib.Rendering;
with Viewer_Sound;

package body Viewer_Players is
   use Ada.Strings.Unbounded;
   use type Ada.Real_Time.Time;
   use type Ada.Streams.Stream_Element_Offset;
   use type Videolib.Status_Code;
   use type Audiolib.Status_Code;
   use type Viewer_Media.Bytes_Access;

   protected body Control is
      procedure Give (Value : Order) is
      begin
         if Pending /= Stop_Order then
            Pending := (if Value = Toggle_Order and then Pending = Toggle_Order then None else Value);
         end if;
      end Give;

      procedure Take (Value : out Order) is
      begin
         Value := Pending;
         Pending := None;
      end Take;

      procedure Publish (Pixels : Guikit.Shared_Bytes.Bytes; Width, Height : Natural) is
      begin
         Shown := Pixels;
         Shown_Width := Width;
         Shown_Height := Height;
         Count := Count + 1;
      end Publish;

      procedure Set_Phase (Value : Phase) is
      begin
         if Current /= Value then
            Current := Value;
            Count := Count + 1;
         end if;
      end Set_Phase;

      procedure Set_Position (Value : Duration) is
      begin
         Played := Value;
      end Set_Position;

      procedure Set_Heard (Value : Boolean) is
      begin
         Heard := Value;
      end Set_Heard;

      function Get_Phase return Phase is (Current);

      procedure Get_Frame (Pixels : out Guikit.Shared_Bytes.Bytes; Width, Height : out Natural) is
      begin
         Pixels := Shown;
         Width := Shown_Width;
         Height := Shown_Height;
      end Get_Frame;

      function Get_Serial return Natural is (Count);
      function Get_Position return Duration is (Played);
      function Get_Heard return Boolean is (Heard);
   end Control;

   --  A frame drawn to RGBA within Most_Width x Most_Height, or empty when it cannot be.
   procedure Draw (Frame : Videolib.Frames.Frame; Link : not null access Control) is
      Options : constant Videolib.Rendering.Render_Options :=
        (Videolib.Rendering.Default_Options with delta Mode => Videolib.Rendering.Fit_Within,
                                                       Width => Most_Width, Height => Most_Height);
      Width, Height : Natural;
      Status : Videolib.Status_Code;
      Report : Videolib.Rendering.Render_Report;
   begin
      Videolib.Rendering.Output_Size (Videolib.Frames.Info (Frame), Options, Width, Height, Status);
      if Status /= Videolib.Ok or else Width = 0 or else Height = 0 then
         return;
      end if;
      declare
         type Pixel_Access is access Ada.Streams.Stream_Element_Array;
         procedure Free is new Ada.Unchecked_Deallocation (Ada.Streams.Stream_Element_Array, Pixel_Access);
         Size : constant Ada.Streams.Stream_Element_Offset := Ada.Streams.Stream_Element_Offset (Width * Height * 4);
         Target : Pixel_Access := new Ada.Streams.Stream_Element_Array (1 .. Size);
         Copy : Guikit.Shared_Bytes.Byte_Vectors.Vector;
      begin
         Videolib.Rendering.Render_To (Frame, Target.all, Videolib.Byte_Count (Width * 4), Report, Status, Options);
         if Status = Videolib.Ok then
            Copy.Reserve_Capacity (Ada.Containers.Count_Type (Size));
            for B of Target.all loop
               Copy.Append (Interfaces.Unsigned_8 (B));
            end loop;
            Link.Publish (Guikit.Shared_Bytes.To_Shared (Copy), Width, Height);
         end if;
         Free (Target);
      end;
   end Draw;

   --  The media went to the system's sound output through the library players, or to a sound program.
   type Route is (Library, Program);

   task body Runner is
      Mine : Viewer_Media.Prepared;
      --  A video, with its sound, and a sound alone: played by videolib and audiolib, timed by the sound heard.
      Movie : Videolib.Players.Player;
      Clip : Audiolib.Playback.Player;
      --  A sound alone where there is no sound output, or for a test's stand-in program.
      Sound : Viewer_Sound.Playing;
      Way : Route := Library;
      Status : Videolib.Status_Code := Videolib.Ok;
      Request : Order;
      Started : Ada.Real_Time.Time := Ada.Real_Time.Clock;
      Before : Duration := 0.0;
      Length : Duration := 0.0;
      Current : Phase := Playing;
      Shown_Serial : Natural := 0;
      Frame : Videolib.Frames.Frame;

      --  A test's stand-in program takes the sound, so nothing is heard.
      function Testing return Boolean is (Ada.Strings.Unbounded.Length (Viewer_Sound.Program) > 0);

      --  How far the media has got; while not playing, where it stood when that stopped.
      function Played return Duration is
        (if Current /= Playing then Before
         elsif Mine.Video /= null then Duration (Long_Float (Movie.Position) / 1.0E9)
         elsif Way = Library then
           (if Clip.Sample_Rate = 0 then Before
            else Duration (Long_Float (Clip.Position) / Long_Float (Clip.Sample_Rate)))
         else Before + Ada.Real_Time.To_Duration (Ada.Real_Time.Clock - Started));

      procedure Change (Value : Phase) is
      begin
         if Current = Playing and then Value /= Playing then
            Before := Played;
         end if;
         Current := Value;
         --  Where it stands first, so whoever sees the new phase sees where the media stopped.
         Link.Set_Position (Played);
         Link.Set_Phase (Value);
      end Change;

      --  The sound program from a point, where the library players cannot play the sound.
      procedure Program_From (Point : Duration) is
      begin
         Started := Ada.Real_Time.Clock;
         Before := Point;
         Link.Set_Heard (Viewer_Sound.Start (Sound, Mine.Wave.all, Mine.Rate, Mine.Channels, Point));
      end Program_From;

      procedure Begin_Media is
         Got : Audiolib.Status_Code := Audiolib.Unsupported_Feature;
      begin
         if Mine.Video /= null then
            if Testing or else not Audiolib.Playback.Output_Available then
               --  The picture from videolib, the sound from a program, roughly in step.
               Movie.Play_Memory (Mine.Video.all, Status, Sound => False, Name_Shown => "PDF Viewer");
               if Status = Videolib.Ok and then Mine.Wave /= null and then Mine.Rate > 0 and then Mine.Channels > 0
               then
                  Way := Program;
                  Program_From (0.0);
               end if;
            else
               Movie.Play_Memory (Mine.Video.all, Status, Name_Shown => "PDF Viewer");
            end if;
         elsif Mine.Wave /= null and then Mine.Rate > 0 and then Mine.Channels > 0 then
            Length := Duration (Long_Float (Mine.Wave'Length - 44) / Long_Float (Mine.Rate * Mine.Channels * 2));
            if not Testing then
               Clip.Play_Memory (Mine.Wave.all, Got, Name_Shown => "PDF Viewer");
            end if;
            if Got = Audiolib.Ok then
               Way := Library;
               Link.Set_Heard (True);
            else
               Way := Program;
               Program_From (0.0);
            end if;
         end if;
      end Begin_Media;

      procedure Toggle is
      begin
         case Current is
            when Playing =>
               Before := Played;
               Movie.Pause;
               Clip.Pause;
               if Way = Program then
                  Viewer_Sound.Stop (Sound);
               end if;
               Change (Paused);
            when Paused | Ended =>
               if Current = Ended then
                  Before := 0.0;
               end if;
               Movie.Resume;
               Clip.Resume;
               if Way = Program then
                  Program_From (Before);
               end if;
               Change (Playing);
            when Idle | Failed =>
               null;
         end case;
      end Toggle;

      --  The state of the library players, and a new picture drawn.
      procedure Follow is
      begin
         if Mine.Video /= null then
            if Movie.Serial /= Shown_Serial then
               Shown_Serial := Movie.Serial;
               Movie.Current_Frame (Frame);
               Draw (Frame, Link);
            end if;
            case Movie.State is
               when Videolib.Players.Ended =>
                  Viewer_Sound.Stop (Sound);
                  Change (Ended);
               when Videolib.Players.Failed | Videolib.Players.Idle =>
                  Viewer_Sound.Stop (Sound);
                  Change (Failed);
               when others =>
                  null;
            end case;
         elsif Way = Library then
            case Clip.State is
               when Audiolib.Playback.Ended => Change (Ended);
               when Audiolib.Playback.Failed | Audiolib.Playback.Idle => Change (Failed);
               when others => null;
            end case;
         elsif Played >= Length then
            Before := Length;
            Viewer_Sound.Stop (Sound);
            Change (Ended);
         end if;
      end Follow;
   begin
      accept Begin_Play (Media : Viewer_Media.Prepared) do
         Mine := Media;
      end Begin_Play;
      Begin_Media;
      if Status /= Videolib.Ok then
         Change (Failed);
      else
         Change (Playing);
      end if;
      loop
         Link.Take (Request);
         exit when Request = Stop_Order;
         if Request = Toggle_Order then
            Toggle;
         end if;
         if Current = Playing then
            Follow;
         end if;
         Link.Set_Position (Played);
         delay (if Current = Playing then 0.008 else 0.02);
      end loop;
      Movie.Stop;
      Clip.Stop;
      Viewer_Sound.Stop (Sound);
      Viewer_Media.Release (Mine);
   exception
      when others =>  --  AQ: audited exception boundary. A player that fails says so; the window goes on.
         Movie.Stop;
         Clip.Stop;
         Viewer_Sound.Stop (Sound);
         Viewer_Media.Release (Mine);
         Link.Set_Phase (Failed);
   end Runner;

   --  How long stopping waits for the player task, before and after aborting it.
   Most_Stop_Wait : constant Duration := 5.0;

   procedure Free_Control is new Ada.Unchecked_Deallocation (Control, Control_Access);
   procedure Free_Runner is new Ada.Unchecked_Deallocation (Runner, Runner_Access);

   procedure Stop (Item : in out Player) is
   begin
      if Item.Worker /= null then
         Item.Link.Give (Stop_Order);
         --  The task ends at its next step, at most one frame's drawing away. One stuck in a decoder or the
         --  sound program is aborted after Most_Stop_Wait, so it never holds up the window or the program's end.
         for Step in 1 .. Natural (Most_Stop_Wait / 0.002) loop
            exit when Item.Worker'Terminated;
            delay 0.002;
         end loop;
         if not Item.Worker'Terminated then
            abort Item.Worker.all;
            for Step in 1 .. Natural (Most_Stop_Wait / 0.002) loop
               exit when Item.Worker'Terminated;
               delay 0.002;
            end loop;
         end if;
         if not Item.Worker'Terminated then
            --  Still not ended: its task and shared state are left, never freed while it may use them.
            Item.Worker := null;
            Item.Link := null;
         else
            Free_Runner (Item.Worker);
         end if;
      end if;
      Free_Control (Item.Link);
      Item.Video := False;
      Item.Name := Null_Unbounded_String;
   end Stop;

   procedure Start (Item : in out Player; Media : in out Viewer_Media.Prepared) is
   begin
      Stop (Item);
      Item.Link := new Control;
      Item.Video := Media.Video /= null;
      Item.Name := Media.Title;
      Item.Link.Set_Phase (Playing);
      Item.Worker := new Runner (Item.Link);
      Item.Worker.Begin_Play (Media);
      Media := (others => <>);
   end Start;

   procedure Toggle (Item : in out Player) is
   begin
      if Item.Link /= null then
         Item.Link.Give (Toggle_Order);
      end if;
   end Toggle;

   function State (Item : Player) return Phase is (if Item.Link = null then Idle else Item.Link.Get_Phase);

   function Has_Video (Item : Player) return Boolean is (Item.Video);

   function Title (Item : Player) return String is (To_String (Item.Name));

   procedure Frame (Item : Player; Pixels : out Guikit.Shared_Bytes.Bytes; Width, Height : out Natural) is
   begin
      if Item.Link = null then
         Pixels := Guikit.Shared_Bytes.Empty;
         Width := 0;
         Height := 0;
      else
         Item.Link.Get_Frame (Pixels, Width, Height);
      end if;
   end Frame;

   function Serial (Item : Player) return Natural is (if Item.Link = null then 0 else Item.Link.Get_Serial);

   function Position (Item : Player) return Duration is
     (if Item.Link = null then 0.0 else Item.Link.Get_Position);

   function Sound_Heard (Item : Player) return Boolean is (Item.Link = null or else Item.Link.Get_Heard);

end Viewer_Players;
