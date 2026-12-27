with Ada.Containers;
with Ada.Real_Time;
with Ada.Streams;
with Ada.Unchecked_Deallocation;
with Interfaces;
with Videolib;
with Videolib.Frames;
with Videolib.Playback;
with Videolib.Rendering;
with Viewer_Sound;

package body Viewer_Players is
   use Ada.Strings.Unbounded;
   use type Ada.Real_Time.Time;
   use type Ada.Streams.Stream_Element_Offset;
   use type Videolib.Status_Code;
   use type Videolib.Tick;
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

   --  The clock a video session runs on: what the Runner last set, from the sound heard or elapsed time.
   type Sound_Clock is limited new Videolib.Playback.Clock with record
      Value : Videolib.Tick := 0 with Atomic;
   end record;

   overriding function Now (Item : Sound_Clock) return Videolib.Tick is (Item.Value);

   --  How far into the sound the listener has got, or Otherwise when the sound output does not play it.
   function Heard_Or (Sound : Viewer_Sound.Playing; Otherwise : Duration) return Duration is
     (if Viewer_Sound.Through_Output (Sound) then Viewer_Sound.Heard (Sound) else Otherwise);

   --  Whether a sound without video is over: all heard on the sound output, else Played reached Length.
   function Sound_Done (Sound : in out Viewer_Sound.Playing; Played, Length : Duration) return Boolean is
   begin
      if Viewer_Sound.Through_Output (Sound) then
         return Viewer_Sound.Finished (Sound);
      end if;
      return Played >= Length;
   end Sound_Done;

   task body Runner is
      Mine : Viewer_Media.Prepared;
      --  Before the session, which holds on to it until it is closed.
      Time : aliased Sound_Clock;
      --  What the clock had reached when the video last started again from the beginning: it never goes back.
      Restarts : Videolib.Tick := 0;
      Session : Videolib.Playback.Session;
      Sound : Viewer_Sound.Playing;
      Status : Videolib.Status_Code := Videolib.Ok;
      Frame : Videolib.Frames.Frame;
      Event : Videolib.Playback.Event;
      Got : Videolib.Status_Code;
      Request : Order;
      Started : Ada.Real_Time.Time := Ada.Real_Time.Clock;
      Before : Duration := 0.0;
      Length : Duration := 0.0;
      Current : Phase := Playing;

      --  How far the media has got: the sound heard, while the sound output plays it; else elapsed time.
      function Played return Duration is
        (if Current /= Playing then Before
         else Heard_Or (Sound, Before + Ada.Real_Time.To_Duration (Ada.Real_Time.Clock - Started)));

      --  The session's clock follows Played, so frames are shown when their sound is heard.
      procedure Set_Clock is
      begin
         Time.Value := Restarts + Videolib.Tick (Long_Float (Played) * 1.0E9);
      end Set_Clock;

      --  The sound output has played all: the picture goes on by elapsed time from where the sound ended.
      procedure Sound_Over is
      begin
         if Viewer_Sound.Through_Output (Sound) and then Viewer_Sound.Finished (Sound) then
            Before := Viewer_Sound.Heard (Sound);
            Started := Ada.Real_Time.Clock;
            Viewer_Sound.Stop (Sound);
         end if;
      end Sound_Over;

      procedure Sound_From (Point : Duration) is
      begin
         if Mine.Wave /= null and then Mine.Rate > 0 and then Mine.Channels > 0 then
            Link.Set_Heard (Viewer_Sound.Start (Sound, Mine.Wave, Mine.Rate, Mine.Channels, Point));
         end if;
      end Sound_From;

      procedure Change (Value : Phase) is
      begin
         Current := Value;
         Link.Set_Phase (Value);
      end Change;

      procedure Resume is
      begin
         if Mine.Video /= null then
            Videolib.Playback.Play (Session, Status);
         end if;
         Started := Ada.Real_Time.Clock;
         Sound_From (Before);
         Change (Playing);
      end Resume;

      procedure Toggle is
      begin
         case Current is
            when Playing =>
               Before := Played;
               if Mine.Video /= null then
                  Videolib.Playback.Pause (Session, Status);
               end if;
               Viewer_Sound.Stop (Sound);
               Change (Paused);
            when Paused =>
               Resume;
            when Ended =>
               if Mine.Video /= null then
                  Videolib.Playback.Stop (Session, Status);
               end if;
               Restarts := Time.Value;
               Before := 0.0;
               Resume;
            when Idle | Failed =>
               null;
         end case;
      end Toggle;

      --  One step of a video: the frame that became due, drawn; events read.
      procedure Video_Step is
      begin
         Sound_Over;
         Set_Clock;
         Videolib.Playback.Poll (Session, Frame, Status);
         loop
            Videolib.Playback.Next_Event (Session, Event, Got);
            exit when Got /= Videolib.Ok;
         end loop;
         if Status = Videolib.Ok then
            Draw (Frame, Link);
         elsif Status = Videolib.End_Of_Stream then
            Before := Played;
            Change (Ended);
         elsif Status in Videolib.Would_Block | Videolib.Need_Output | Videolib.Timestamp_Unavailable then
            delay 0.005;
         else
            Before := Played;
            Viewer_Sound.Stop (Sound);
            Change (Failed);
         end if;
      end Video_Step;
   begin
      accept Begin_Play (Media : Viewer_Media.Prepared) do
         Mine := Media;
      end Begin_Play;
      if Mine.Wave /= null and then Mine.Rate > 0 and then Mine.Channels > 0 then
         Length := Duration (Long_Float (Mine.Wave'Length - 44) / Long_Float (Mine.Rate * Mine.Channels * 2));
      end if;
      if Mine.Video /= null then
         Videolib.Playback.Open_Memory (Session, Mine.Video.all, Status, Time => Time'Unchecked_Access);
         if Status = Videolib.Ok then
            Videolib.Playback.Play (Session, Status);
         end if;
      end if;
      if Status /= Videolib.Ok then
         Change (Failed);
      else
         Started := Ada.Real_Time.Clock;
         Sound_From (0.0);
         Change (Playing);
      end if;
      loop
         Link.Take (Request);
         exit when Request = Stop_Order;
         if Request = Toggle_Order then
            Toggle;
         end if;
         Viewer_Sound.Feed (Sound);
         if Current = Playing and then Mine.Video /= null then
            Video_Step;
         elsif Current = Playing and then Sound_Done (Sound, Played, Length) then
            Before := Length;
            Change (Ended);
         else
            delay 0.02;
         end if;
         Link.Set_Position (Played);
      end loop;
      Viewer_Sound.Stop (Sound);
      Videolib.Playback.Close (Session);
      Viewer_Media.Release (Mine);
   exception
      when others =>  --  AQ: audited exception boundary. A player that fails says so; the window goes on.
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
