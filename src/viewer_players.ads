with Ada.Strings.Unbounded;
with Guikit.Shared_Bytes;
with Viewer_Media;

--  Plays one prepared sound or video on a task of its own, off the window's thread: videolib
--  decodes and times the frames, each due frame is drawn to RGBA for the window to show, and
--  the sound goes to Viewer_Sound. Pausing stops the sound; resuming starts it again where
--  the media clock stands.
package Viewer_Players is

   --  Most pixels across and down a frame is drawn at; the window scales it to its place.
   Most_Width : constant := 1_280;
   Most_Height : constant := 720;

   --  What a player is doing.
   --  @enum Idle Nothing started, or stopped.
   --  @enum Playing Playing.
   --  @enum Paused Paused.
   --  @enum Ended Played to its end; Toggle plays it again.
   --  @enum Failed The media could not be played.
   type Phase is (Idle, Playing, Paused, Ended, Failed);

   --  One player.
   type Player is limited private;

   --  Start playing, stopping what Item played. Item takes the media and frees it.
   --  @param Item The player.
   --  @param Media The prepared media; empty afterwards.
   procedure Start (Item : in out Player; Media : in out Viewer_Media.Prepared);

   --  Pause while playing, resume while paused, and play again from the start once ended.
   --  @param Item The player.
   procedure Toggle (Item : in out Player);

   --  Stop playing and free the media; the player is Idle afterwards.
   --  @param Item The player.
   procedure Stop (Item : in out Player);

   --  What the player is doing.
   --  @param Item The player.
   --  @return Its phase.
   function State (Item : Player) return Phase;

   --  Whether the media has pictures.
   --  @param Item The player.
   --  @return True for video.
   function Has_Video (Item : Player) return Boolean;

   --  The name of what is playing.
   --  @param Item The player.
   --  @return The media's name.
   function Title (Item : Player) return String;

   --  The latest frame, as tightly packed RGBA.
   --  @param Item The player.
   --  @param Pixels The frame; empty before the first.
   --  @param Width Its width.
   --  @param Height Its height.
   procedure Frame (Item : Player; Pixels : out Guikit.Shared_Bytes.Bytes; Width, Height : out Natural);

   --  A count that changes whenever the frame or the phase changes, for redrawing.
   --  @param Item The player.
   --  @return The count.
   function Serial (Item : Player) return Natural;

   --  Seconds played.
   --  @param Item The player.
   --  @return The time played, pauses left out.
   function Position (Item : Player) return Duration;

   --  Whether the sound reached a sound program or service.
   --  @param Item The player.
   --  @return False when there is sound but nothing took it.
   function Sound_Heard (Item : Player) return Boolean;

private

   type Order is (None, Toggle_Order, Stop_Order);

   protected type Control is
      procedure Give (Value : Order);
      procedure Take (Value : out Order);
      procedure Publish (Pixels : Guikit.Shared_Bytes.Bytes; Width, Height : Natural);
      procedure Set_Phase (Value : Phase);
      procedure Set_Position (Value : Duration);
      procedure Set_Heard (Value : Boolean);
      function Get_Phase return Phase;
      procedure Get_Frame (Pixels : out Guikit.Shared_Bytes.Bytes; Width, Height : out Natural);
      function Get_Serial return Natural;
      function Get_Position return Duration;
      function Get_Heard return Boolean;
   private
      Pending : Order := None;
      Current : Phase := Idle;
      Shown : Guikit.Shared_Bytes.Bytes;
      Shown_Width, Shown_Height : Natural := 0;
      Count : Natural := 0;
      Played : Duration := 0.0;
      Heard : Boolean := True;
   end Control;

   type Control_Access is access Control;

   task type Runner (Link : not null access Control) is
      entry Begin_Play (Media : Viewer_Media.Prepared);
   end Runner;

   type Runner_Access is access Runner;

   type Player is limited record
      Link : Control_Access;
      Worker : Runner_Access;
      Video : Boolean := False;
      Name : Ada.Strings.Unbounded.Unbounded_String;
   end record;

end Viewer_Players;
