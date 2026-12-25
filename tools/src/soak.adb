with Ada.Command_Line;
with Ada.Real_Time; use Ada.Real_Time;
with Ada.Strings.Wide_Wide_Unbounded;
with Ada.Text_IO;
with Pdflib; use Pdflib;
with Pdflib.Rendering;
with Pdflib.Pages;
with Pdflib.Diagnostics;
with Viewer_Sessions; use Viewer_Sessions;
with Viewer_Layout;
with Viewer_Images;
with Viewer_Text;

procedure Soak is
   package W renames Ada.Strings.Wide_Wide_Unbounded;
   App : Controller;
   Store : Viewer_Images.Cache;
   Id : Session_Id;
   Code : Status;
   Started : constant Time := Clock;
   Duration_S : constant Positive := (if Ada.Command_Line.Argument_Count = 0 then 7200
                                      else Positive'Value (Ada.Command_Line.Argument (1)));
   Deadline : constant Time := Started + Seconds (Duration_S);
   Report : Time := Started + Seconds (60);
   Cycles, Tiles, Searches : Natural := 0;
   Digest : Fingerprint := [others => ' '];
   Peak : Byte_Count := 0;
   procedure Require (Check : Boolean) is
   begin
      if not Check then
         raise Program_Error with "soak invariant failed at round" & Cycles'Image;
      end if;
   end Require;
   procedure Receive (Version : Stamp; Value : Viewer_Text.Reply) is
   begin
      Require (Version.Id = Id and then Value.Code = Success and then Value.Results.Last_Index = 1);
      Searches := Searches + 1;
   end Receive;
   procedure Display
     (Version : Stamp; Request : Tile_Request; Page : Pages.Page_Descriptor;
      Mapping : Viewer_Layout.Placement; Image : Rendering.Surface; Outcome : Status;
      Quality : Diagnostics.Quality_Flags; Fixed : Boolean)
   is
      pragma Unreferenced (Mapping, Quality, Fixed);
      Result : Status;
   begin
      Require (Version = Inspect (App, Id).Version and then Page.Index = 1 and then Outcome = Success);
      Viewer_Images.Put (Store, Version, Request, Image, Outcome, Result);
      Require (Result = Success);
      Tiles := Tiles + 1;
   end Display;
   procedure Drain is
      Until_Time : constant Time := Clock + Seconds (30);
   begin
      while Pending (App) > 0 loop
         Require (Clock < Until_Time);
         Poll (App, Display => Display'Access, Text_Ready => Receive'Access);
         delay 0.001;
      end loop;
   end Drain;
   procedure Progress is
   begin
      Ada.Text_IO.Put_Line ("elapsed" & To_Duration (Clock - Started)'Image & " rounds" & Cycles'Image
                            & " tiles" & Tiles'Image & " searches" & Searches'Image & " peak bytes" & Peak'Image);
      Ada.Text_IO.Flush;
   end Progress;
   procedure Check_Retirement is
   begin
      declare
         U : constant Usage := Resources (App);
      begin
         Require (U.Library_Bytes = 0 and then U.Resident_Tiles = 0 and then U.Admitted = 0
                  and then U.Preview_Bytes = 0 and then U.Peak <= 3 and then U.Workers = 0
                  and then Searches = Cycles and then Tiles = Cycles * 2 and then Selected (App) = 0);
      end;
   end Check_Retirement;

begin
   Start (App, "share/fonts/urw-base35", Code);
   Require (Code = Success);
   loop
      Open (App, "tests/fixtures/basic.pdf", Id, Code);
      Require (Code = Success);
      Drain;
      if Cycles = 0 then
         Digest := Inspect (App, Id).Digest;
      end if;
      Require (Inspect (App, Id).Result = Success and then Inspect (App, Id).Digest = Digest);
      Request_Text (App, Id, (Query => W.To_Unbounded_Wide_Wide_String ("Reader"), others => <>), Code);
      Require (Code = Success);
      for Turn in 0 .. 3 loop
         Move_View (App, Id);
         Request_Tile (App, Id, (Factor => 0.5 + Long_Float ((Cycles + Turn) mod 8) * 0.25,
                       Turn => 90 * Turn, others => <>), Code);
         Require (Code = Success);
         if Turn mod 2 = 1 then
            Drain;
         end if;
      end loop;
      Peak := Byte_Count'Max (Peak, Resources (App).Library_Bytes);
      Require (Peak < 128 * 1024 * 1024);
      Viewer_Images.Retire (Store, Id);
      Close (App, Id);
      Drain;
      Cycles := Cycles + 1;
      Check_Retirement;
      exit when Clock >= Deadline;
      if Clock >= Report then
         Progress;
         Report := Clock + Seconds (60);
      end if;
   end loop;
   Shutdown (App);
   Progress;
   Ada.Text_IO.Put_Line ("PASS soak");
exception
   when others =>  --  AQ: audited exception boundary. Stop session workers before propagating.
      Shutdown (App);
      raise;
end Soak;
