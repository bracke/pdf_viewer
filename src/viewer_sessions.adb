with Viewer_Limits;
with Ada.Strings.Wide_Wide_Unbounded;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Pdflib.Annotations;
with Pdflib.Search;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Unchecked_Deallocation;
with CryptoLib.Secure_Wipe;
with Hostkit.Fs;
with Pdflib.Cancellation;
with Pdflib.Contexts;
with Pdflib.Documents;
with Viewer_Revocation;
with Viewer_Sources;

package body Viewer_Sessions is
   use Pdflib;
   use type Viewer_Text.Operation;
   protected Sequence is
      procedure Next (Id : out Session_Id);
   private
      Last : Session_Id := 0;
   end Sequence;
   protected body Sequence is
      procedure Next (Id : out Session_Id) is
      begin
         Last := Last + 1;
         Id := Last;
      end Next;
   end Sequence;

   procedure Clear (Item : in out Secret) is
   begin
      CryptoLib.Secure_Wipe.Wipe (Item.Bytes'Address, Item.Bytes'Length);
      Item.Used := 0;
      Item.Characters := 0;
   end Clear;
   overriding procedure Finalize (Item : in out Secret) is
   begin
      Clear (Item);
   end Finalize;
   function Length (Item : Secret) return Natural is (Item.Characters);

   procedure Move (From : in out Secret; Into : in out Secret) is separate;
   procedure Use_Text (Item : Secret; Action : not null access procedure (Text : String)) is separate;

   procedure Type_Character (Item : in out Secret; Value : Wide_Wide_Character) is separate;

   procedure Backspace (Item : in out Secret) is
      Last : constant Natural := Item.Used;
   begin
      if Last > 0 then
         loop
            Item.Used := Item.Used - 1;
            exit when Item.Used = 0 or else Character'Pos (Item.Bytes (Item.Used + 1)) not in 128 .. 191;
         end loop;
         CryptoLib.Secure_Wipe.Wipe (Item.Bytes (Item.Used + 1)'Address, Last - Item.Used);
         Item.Characters := Item.Characters - 1;
      end if;
   end Backspace;

   function Mask (Item : Secret) return String is ([1 .. Item.Characters => '*']);

   procedure Set (Item : in out Secret; Text : String; Accepted : out Boolean) is
      Remaining, Count : Natural := 0;
      Low : Natural := 128;
      High : Natural := 191;
      function Begin_Character (C : Character) return Boolean is
      begin
         Count := Count + 1;
         case Character'Pos (C) is
            when 1 .. 127 => null;
            when 194 .. 223 => Remaining := 1;
            when 224 .. 239 =>
               Remaining := 2;
               if Character'Pos (C) = 224 then
                  Low := 160;
               elsif Character'Pos (C) = 237 then
                  High := 159;
               end if;
            when 240 .. 244 =>
               Remaining := 3;
               if Character'Pos (C) = 240 then
                  Low := 144;
               elsif Character'Pos (C) = 244 then
                  High := 143;
               end if;
            when others => return False;
         end case;
         return True;
      end Begin_Character;
   begin
      Clear (Item);
      Accepted := False;
      if Text'Length > Item.Bytes'Length then
         return;
      end if;
      for C of Text loop
         if Remaining > 0 then
            if Character'Pos (C) not in Low .. High then
               return;
            end if;
            Remaining := Remaining - 1;
            Low := 128;
            High := 191;
         elsif not Begin_Character (C) then
            return;
         end if;
      end loop;
      if Remaining = 0 then
         Item.Bytes (1 .. Text'Length) := Text;
         Item.Used := Text'Length;
         Item.Characters := Count;
         Accepted := True;
      end if;
   end Set;

   type Source is limited record
      References : Positive := 1;
      File : aliased Viewer_Sources.File;
      Doc : Documents.Document;
      Path : Unbounded_String;
   end record;
   type Lease is access Source;
   procedure Free is new Ada.Unchecked_Deallocation (Source, Lease);
   --  Only the controller changes reference counts.
   procedure Drop (Owner : in out Lease) is
   begin
      if Owner /= null then
         if Owner.References = 1 then
            Owner.Doc.Close;
            Free (Owner);
         else
            Owner.References := Owner.References - 1;
            Owner := null;
         end if;
      end if;
   end Drop;

   type Content_Key is record
      Id : Session_Id;
      Document, Configuration : Generation;
      Page : Positive;
      Mode : Display_Lists.Build_Mode;
      Resolution : Long_Float;
   end record;
   --  Reference counts and LRU stamps are confined to the controller.
   type Content is limited record
      Refs : Positive := 1;
      Age : Generation := 0;
      Key : Content_Key;
      Descriptor : Pages.Page_Descriptor;
      List : Display_Lists.Display_List;
      Flags : Diagnostics.Quality_Flags := Diagnostics.No_Flags;
      Fixed : Boolean := False;
   end record;
   type Content_Access is access Content;
   type Pixels is limited record
      Refs : Positive := 1;
      Age : Generation := 0;
      Key : Content_Key;
      Request : Tile_Request;
      Descriptor : Pages.Page_Descriptor;
      Mapping : Viewer_Layout.Placement;
      Image : Rendering.Surface;
      Flags : Diagnostics.Quality_Flags := Diagnostics.No_Flags;
      Fixed : Boolean := False;
      Outcome : Status := Invalid_State;
   end record;
   type Pixels_Access is access Pixels;
   type List_Cache is array (1 .. 12) of Content_Access;
   type Tile_Cache is array (1 .. 40) of Pixels_Access;
   procedure Free is new Ada.Unchecked_Deallocation (Content, Content_Access);
   procedure Free is new Ada.Unchecked_Deallocation (Pixels, Pixels_Access);

   procedure Drop (P : in out Content_Access) is
   begin
      if P /= null then
         if P.Refs = 1 then
            Free (P);
         else
            P.Refs := P.Refs - 1;
            P := null;
         end if;
      end if;
   end Drop;

   procedure Drop (P : in out Pixels_Access) is
   begin
      if P /= null then
         if P.Refs = 1 then
            Free (P);
         else
            P.Refs := P.Refs - 1;
            P := null;
         end if;
      end if;
   end Drop;

   type Work is limited record
      Reading, Disclose : Boolean := False;
      Request : Viewer_Text.Request;
      Reply : Viewer_Text.Reply;
      Describing, Full : Boolean := False;
      Panel : Viewer_Details.Panel;
      Verifying, Signed_Partial, Attached_Partial, Media_Partial, System_Trust, Online : Boolean := False;
      Signed : Viewer_Signatures.Lists.Vector;
      Anchors : Viewer_Signatures.Anchor_Lists.Vector;
      Attached : Viewer_Attachments.Lists.Vector;
      Media : Viewer_Media.Lists.Vector;
      Found_Layers : Viewer_Layers.Lists.Vector;
      Layers_Partial : Boolean := False;
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices;
      Descriptor : Pages.Page_Descriptor;
      Content_Item : Content_Access;
      Tile : Pixels_Access;
      Cached, Reuse : Boolean := False;
      Opening, Retry, Background : Boolean := False;
      Version : Stamp;
      Attempt : Generation := 0;
      Input : Secret;
      Owner : Lease;
      Token : aliased Cancellation.Token;
      Info : Snapshot;
      Page, Edge : Positive := 1;
      Charge : Natural := 0;
      Image : Rendering.Surface;
      Invalid : Boolean := False;
   end record;
   type Job is access Work;
   type Jobs is array (Positive range <>) of Job;
   procedure Free is new Ada.Unchecked_Deallocation (Work, Job);

   protected type Queue is
      procedure Submit (J : Job; Accepted : out Boolean);
      entry Take (Boolean) (J : out Job);
      entry Finish (J : Job);
      procedure Collect (J : out Job);
      procedure Stop;
      procedure Drawing (Start : Boolean);
      function Counts return Usage;
   private
      Waiting : Jobs (1 .. 64);
      Ready : Jobs (1 .. 16);
      N, Front, Done : Natural := 0;
      Stats : Usage;
      Closing : Boolean := False;
      Streak : Natural range 0 .. 4 := 0;
   end Queue;
   function Choose_Job (Waiting : Jobs; N : Positive; Background : Boolean) return Positive is
   begin
      for I in 1 .. N loop
         if Waiting (I).Background = Background then
            return I;
         end if;
      end loop;
      return 1;
   end Choose_Job;
   protected body Queue is
      procedure Submit (J : Job; Accepted : out Boolean) is
      begin
         Accepted := N < Waiting'Length and then not Closing;
         if Accepted then
            N := N + 1;
            Waiting (N) := J;
            if not J.Background then
               Front := Front + 1;
            end if;
         end if;
      end Submit;
      entry Take (for Dedicated in Boolean) (J : out Job)
        when Closing or else Front > 0 or else (not Dedicated and then N > 0)
      is
         Pick : Positive := 1;
         Prefer_Back : constant Boolean := not Dedicated and then (Front = 0 or else (Streak = 4 and then N > Front));
      begin
         if N = 0 then
            J := null;
            return;
         end if;
         Pick := Choose_Job (Waiting, N, Prefer_Back);
         Stats.Workers := Stats.Workers + 1;
         Stats.Peak := Natural'Max (Stats.Workers, Stats.Peak);
         J := Waiting (Pick);
         if J.Background then
            Streak := 0;
         else
            Front := Front - 1;
            Streak := Natural'Min (4, Streak + 1);
         end if;
         Waiting (Pick .. N - 1) := Waiting (Pick + 1 .. N);
         Waiting (N) := null;
         N := N - 1;
      end Take;
      entry Finish (J : Job) when Done < Ready'Length is
      begin
         Stats.Workers := Stats.Workers - 1;
         Done := Done + 1;
         Ready (Done) := J;
      end Finish;
      procedure Collect (J : out Job) is
      begin
         J := Ready (1);
         if Done > 0 then
            Ready (1 .. Done - 1) := Ready (2 .. Done);
            Ready (Done) := null;
            Done := Done - 1;
         end if;
      end Collect;
      function Counts return Usage is (Stats);
      procedure Drawing (Start : Boolean) is
      begin
         Stats.Drawing := Stats.Drawing + (if Start then 1 else -1);
      end Drawing;
      procedure Stop is
      begin
         Closing := True;
      end Stop;
   end Queue;

   type Tab is record
      Info : Snapshot;
      Requested : Unbounded_String;
      Attempt : Generation := 0;
      Repair : Boolean := True;
      --  A second session of an open file, for a split view.
      Again : Boolean := False;
      Owner : Lease;
      --  The user's layer choices, copied into every job.
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices;
   end record;
   type Tabs is array (1 .. 32) of Tab;
   task type Worker (S : not null State_Access; Dedicated : Boolean) is
      pragma Storage_Size (16 * 1024 * 1024);
   end Worker;
   type Worker_Access is access Worker;
   type Pool is array (1 .. 3) of Worker_Access;
   type State is limited record
      Library : Contexts.Context;
      Fonts : Unbounded_String;
      List : Tabs;
      Lists : List_Cache;
      Tiles : Tile_Cache;
      Clock : Generation := 0;
      List_Hits, Tile_Hits : Natural := 0;
      Current : Session_Id := 0;
      Active : Jobs (1 .. 83);
      Reserved, Outstanding : Natural := 0;
      Channel : Queue;
      Workers : Pool;
   end record;

   procedure Execute (S : State_Access; J : Job) is separate;

   task body Worker is
      J : Job;
   begin
      loop
         S.Channel.Take (Dedicated) (J);
         exit when J = null;
         begin
            Execute (S, J);
         exception
            when others =>  --  AQ: audited exception boundary. Finish the job and wipe input even on decoder failure.
               J.Info.Result := Internal_Error;
         end;
         Clear (J.Input);
         S.Channel.Finish (J);
      end loop;
   end Worker;

   procedure Start (App : in out Controller; Fonts : String; Result : out Pdflib.Status) is
   begin
      Result := Invalid_State;
      if App.Data /= null or else Fonts'Length not in 1 .. 32_768 then
         return;
      end if;
      App.Data := new State;
      App.Data.Library.Create (Result => Result);
      if Result /= Success then
         Shutdown (App);
         return;
      end if;
      App.Data.Fonts := To_Unbounded_String (Fonts);
      for I in Pool'Range loop
         App.Data.Workers (I) := new Worker (App.Data, I = 1);
      end loop;
   exception
      when others =>  --  AQ: audited exception boundary. Stop partially started workers and propagate.
         Shutdown (App);
         raise;
   end Start;

   function Find (S : State_Access; Id : Session_Id) return Natural is
   begin
      if S /= null then
         for I in Tabs'Range loop
            if S.List (I).Info.Version.Id = Id then
               return I;
            end if;
         end loop;
      end if;
      return 0;
   end Find;

   function Inspect (App : Controller; Id : Session_Id) return Snapshot is
      I : constant Natural := Find (App.Data, Id);
   begin
      return (if I = 0 or else Id = 0 then (others => <>) else App.Data.List (I).Info);
   end Inspect;

   function Selected (App : Controller) return Session_Id is
     (if App.Data = null then 0 else App.Data.Current);

   function Allowed (App : Controller; Id : Session_Id; Command : Action) return Boolean is
      Info : constant Snapshot := Inspect (App, Id);
      Sec : Security.Security_Info renames Info.Security;
      Full : constant Boolean := not Sec.Encrypted or else Sec.Owner_Access;
      function Content_Allowed return Boolean is
      begin
         case Command is
            when Copy_Text | Export_Text | Expose_Selection =>
               return not Info.Inconsistent and then (Full or else Sec.Allowed.Copy);
            when Save_Content | Save_Quote => return not Sec.Encrypted;
            when Print_Pages => return Full or else Sec.Allowed.Print;
            when Accessible_Text =>
               return not Info.Inconsistent and then (Full or else Sec.Allowed.Extract_For_Accessibility);
            when others => return True;
         end case;
      end Content_Allowed;
   begin
      if Info.Version.Id = 0 then
         return False;
      end if;
      case Command is
         when Close_Tab => return True;
         when Reopen => return not Info.Busy;
         when Retry_Password => return Info.Password /= None and then not Info.Busy;
         when others => null;
      end case;
      if Info.Pages = 0 or else Info.Changed then
         return False;
      end if;
      return Content_Allowed;
   end Allowed;

   function Pending (App : Controller) return Natural is
     (if App.Data = null then 0 else App.Data.Outstanding);

   function Resources (App : Controller) return Usage is
      S : constant State_Access := App.Data;
      Value : Usage;
   begin
      if S /= null then
         Value := S.Channel.Counts;
         Value.Library_Bytes := S.Library.Live_Bytes;
         Value.Admitted := S.Library.Active_Operations;
         Value.Preview_Bytes := S.Reserved;
         Value.List_Hits := S.List_Hits;
         Value.Tile_Hits := S.Tile_Hits;
         for P of S.Tiles loop
            if P /= null then
               Value.Resident_Tiles := Value.Resident_Tiles + 1;
            end if;
         end loop;
      end if;
      return Value;
   end Resources;

   procedure Release (S : State_Access; J : in out Job) is
   begin
      for A of S.Active loop
         if A = J then
            A := null;
            S.Outstanding := S.Outstanding - 1;
            S.Reserved := Viewer_Limits.Release (S.Reserved, J.Charge);
            exit;
         end if;
      end loop;
      Drop (J.Tile);
      Drop (J.Content_Item);
      Drop (J.Owner);
      Free (J);
   end Release;

   procedure Submit (S : State_Access; J : in out Job; Result : out Status) is
      Accepted : Boolean;
   begin
      Result := Resource_Limit_Exceeded;
      if J.Version.Id /= 0 and then Find (S, J.Version.Id) > 0 then
         J.Layers := S.List (Find (S, J.Version.Id)).Layers;
      end if;
      if Viewer_Limits.Fits (S.Reserved, J.Charge) then
         for A of S.Active loop
            if A = null then
               S.Channel.Submit (J, Accepted);
               exit when not Accepted;
               A := J;
               S.Outstanding := S.Outstanding + 1;
               S.Reserved := Viewer_Limits.Reserve (S.Reserved, J.Charge);
               Result := Success;
               return;
            end if;
         end loop;
      end if;
      Release (S, J);
   end Submit;

   procedure Stage
     (S : State_Access; T : in out Tab; Input : in out Secret'Class; Retry : Boolean; Result : out Status) is
      J : Job := new Work;
   begin
      J.Opening := True;
      J.Retry := Retry;
      J.Version := T.Info.Version;
      J.Attempt := T.Attempt + 1;
      J.Owner := new Source;
      J.Owner.Path := T.Requested;
      J.Info.Repair_Mode := T.Repair;
      J.Input.Bytes := Input.Bytes;
      J.Input.Used := Input.Used;
      Clear (Input);
      Submit (S, J, Result);
      if Result = Success then
         T.Attempt := T.Attempt + 1;
         T.Info.Password := None;
         T.Info.Busy := True;
      end if;
   end Stage;

   procedure Open
     (App : in out Controller; Path : String; Id : out Session_Id; Result : out Pdflib.Status;
      Repair : Boolean := True; Again : Boolean := False)
   is
      S : constant State_Access := App.Data;
      I : constant Natural := Find (S, 0);
      Empty : Secret;
   begin
      Id := 0;
      Result := Invalid_Argument;
      if S = null or else Path'Length not in 1 .. 32_768 or else (for some C of Path => C = ASCII.NUL) then
         return;
      end if;
      for T of S.List loop
         if T.Requested = Path and then not Again then
            Id := T.Info.Version.Id;
            S.Current := Id;
            Result := Success;
            return;
         end if;
      end loop;
      if I = 0 then
         Result := Resource_Limit_Exceeded;
         return;
      end if;
      declare
         T : Tab renames S.List (I);
      begin
         Sequence.Next (T.Info.Version.Id);
         T.Requested := To_Unbounded_String (Path);
         T.Repair := Repair;
         T.Again := Again;
         Stage (S, T, Empty, False, Result);
         if Result = Success then
            Id := T.Info.Version.Id;
            S.Current := Id;
         else
            T := (others => <>);
         end if;
      end;
   end Open;

   procedure Reload (App : in out Controller; Id : Session_Id; Repair : Boolean; Result : out Pdflib.Status) is
      Empty : Secret;
   begin
      Result := Invalid_State;
      if Allowed (App, Id, Reopen) then
         declare
            T : Tab renames App.Data.List (Find (App.Data, Id));
         begin
            T.Repair := Repair;
            Stage (App.Data, T, Empty, False, Result);
         end;
      end if;
   end Reload;

   procedure Answer
     (App : in out Controller; Id : Session_Id; Input : in out Secret'Class; Result : out Pdflib.Status) is
   begin
      Result := Invalid_State;
      if Allowed (App, Id, Retry_Password) then
         Stage (App.Data, App.Data.List (Find (App.Data, Id)), Input, True, Result);
      end if;
      Clear (Input);
   exception
      when others =>  --  AQ: audited exception boundary. Wipe the password before propagating.
         Clear (Input);
         raise;
   end Answer;

   procedure Cancel (S : State_Access; Id : Session_Id; Opening : Boolean) is
   begin
      for J of S.Active loop
         if J /= null and then J.Version.Id = Id and then J.Opening = Opening then
            Cancellation.Request (J.Token);
         end if;
      end loop;
   end Cancel;

   procedure Cancel_Open (App : in out Controller; Id : Session_Id) is
      I : constant Natural := Find (App.Data, Id);
   begin
      if I > 0 and then Id /= 0 then
         declare
            T : Tab renames App.Data.List (I);
         begin
            Cancel (App.Data, Id, True);
            T.Attempt := T.Attempt + 1;
            T.Info.Busy := False;
            T.Info.Password := None;
            T.Info.Result := Cancelled;
         end;
      end if;
   end Cancel_Open;

   procedure Preview
     (App : in out Controller; Id : Session_Id; Page, Edge : Positive; Result : out Pdflib.Status;
      Background : Boolean := False)
   is
      J : Job;
   begin
      Result := Invalid_State;
      if not Allowed (App, Id, Read_Page) then
         return;
      end if;
      declare
         T : Tab renames App.Data.List (Find (App.Data, Id));
      begin
         if Page > T.Info.Pages or else Edge not in Viewer_Limits.Edge_Size then
            Result := Invalid_Argument;
            return;
         end if;
         for A of App.Data.Active loop
            if A /= null and then not A.Opening and then not A.Reading
              and then not A.Describing and then A.Tile = null
              and then A.Version = T.Info.Version and then A.Page = Page and then A.Edge = Edge
            then
               Result := Success;
               return;
            end if;
         end loop;
         J := new Work;
         J.Version := T.Info.Version;
         J.Page := Page;
         J.Edge := Edge;
         J.Background := Background;
         J.Charge := Viewer_Limits.Preview (Edge);
         J.Owner := T.Owner;
         J.Owner.References := J.Owner.References + 1;
         Submit (App.Data, J, Result);
      end;
   end Preview;

   procedure Describe
     (App : in out Controller; Id : Session_Id; Page : Positive; Result : out Pdflib.Status;
      Details : Boolean := False) is separate;

   procedure Verify
     (App : in out Controller; Id : Session_Id; Anchors : Viewer_Signatures.Anchor_Lists.Vector;
      Result : out Pdflib.Status; System_Trust : Boolean := False; Online : Boolean := False) is separate;

   procedure Request_Tile
     (App : in out Controller; Id : Session_Id; Request : Tile_Request; Result : out Pdflib.Status;
      Background : Boolean := False) is separate;

   procedure Remember (S : State_Access; J : Job) is separate;

   procedure Retire (S : State_Access; Id : Session_Id) is
   begin
      for P of S.Tiles loop
         if P /= null and then P.Key.Id = Id then
            Drop (P);
         end if;
      end loop;
      for P of S.Lists loop
         if P /= null and then P.Key.Id = Id then
            Drop (P);
         end if;
      end loop;
   end Retire;

   procedure Cancel_Text (App : in out Controller; Id : Session_Id; Kind : Viewer_Text.Operation) is
   begin
      if App.Data /= null then
         for J of App.Data.Active loop
            if J /= null and then J.Reading and then J.Version.Id = Id and then J.Request.Kind = Kind then
               Cancellation.Request (J.Token);
            end if;
         end loop;
      end if;
   end Cancel_Text;

   procedure Request_Text
     (App : in out Controller; Id : Session_Id; Item : Viewer_Text.Request; Result : out Status)
   is
      Info : constant Snapshot := Inspect (App, Id);
      J : Job;
      Access_Mode : constant Boolean := Item.Kind = Viewer_Text.Read_Aloud;
   begin
      Result := Invalid_State;
      if not Allowed (App, Id, (if Access_Mode then Accessible_Text else Search_Page)) then
         return;
      end if;
      Cancel_Text (App, Id, Item.Kind);
      if Item.First.Page > Info.Pages or else Item.Last.Page > Info.Pages
        or else Ada.Strings.Wide_Wide_Unbounded.Length (Item.Query) > Pdflib.Search.Max_Query_Length
      then
         Result := Invalid_Argument;
         return;
      end if;
      J := new Work;
      J.Version := Info.Version;
      J.Reading := True;
      J.Request := Item;
      J.Disclose := Allowed (App, Id, (if Access_Mode then Accessible_Text else Expose_Selection));
      J.Background := True;
      J.Charge := 2_097_152;
      J.Owner := App.Data.List (Find (App.Data, Id)).Owner;
      J.Owner.References := J.Owner.References + 1;
      Submit (App.Data, J, Result);
   end Request_Text;

   procedure Move_View (App : in out Controller; Id : Session_Id) is
      I : constant Natural := Find (App.Data, Id);
   begin
      if I > 0 and then Id /= 0 then
         for J of App.Data.Active loop
            if J /= null and then J.Version.Id = Id and then not J.Opening and then not J.Reading then
               Cancellation.Request (J.Token);
            end if;
         end loop;
         App.Data.List (I).Info.Version.View := App.Data.List (I).Info.Version.View + 1;
      end if;
   end Move_View;

   procedure Choose_Layers
     (App : in out Controller; Id : Session_Id; Choices : Pdflib.Optional_Content.Layer_Choices)
   is
      I : constant Natural := Find (App.Data, Id);
   begin
      if I > 0 and then Id /= 0 then
         App.Data.List (I).Layers := Choices;
         App.Data.List (I).Info.Version.Configuration := App.Data.List (I).Info.Version.Configuration + 1;
      end if;
   end Choose_Layers;

   procedure Close (App : in out Controller; Id : Session_Id) is
      I : constant Natural := Find (App.Data, Id);
   begin
      if I > 0 and then Id /= 0 then
         Cancel (App.Data, Id, True);
         Cancel (App.Data, Id, False);
         Retire (App.Data, Id);
         Drop (App.Data.List (I).Owner);
         App.Data.List (I) := (others => <>);
         if App.Data.Current = Id then
            App.Data.Current := 0;
            for T of App.Data.List loop
               if T.Info.Version.Id /= 0 then
                  App.Data.Current := T.Info.Version.Id;
                  exit;
               end if;
            end loop;
         end if;
      end if;
   end Close;

   procedure Invalidate (S : State_Access; T : in out Tab) is
      Info : Snapshot renames T.Info;
   begin
      Cancel (S, Info.Version.Id, False);
      Retire (S, Info.Version.Id);
      Drop (T.Owner);
      Info.Version.Document := Info.Version.Document + 1;
      Info.Changed := True;
      Info.Result := IO_Error;
      Info.Pages := 0;
      Info.Digest := [others => ' '];
   end Invalidate;

   procedure Poll
     (App : in out Controller;
      Receive : access procedure (Version : Stamp; Page, Width, Height : Positive; Data : Pdflib.Byte_Array) := null;
      Display : access procedure
        (Version : Stamp; Request : Tile_Request; Page : Pdflib.Pages.Page_Descriptor;
         Mapping : Viewer_Layout.Placement; Image : Pdflib.Rendering.Surface;
         Outcome : Pdflib.Status; Quality : Pdflib.Diagnostics.Quality_Flags; Fixed : Boolean) := null;
      Geometry : access procedure (Version : Stamp; Page : Pdflib.Pages.Page_Descriptor) := null;
      Details : access procedure (Version : Stamp; Value : Viewer_Details.Panel) := null;
      Unavailable : access procedure (Version : Stamp; Page : Positive; Panel : Boolean) := null;
      Text_Ready : access procedure (Version : Stamp; Value : Viewer_Text.Reply) := null;
      Signed : access procedure (Version : Stamp; Value : Viewer_Signatures.Lists.Vector; Partial : Boolean) := null;
      Attached : access procedure (Version : Stamp; Value : Viewer_Attachments.Lists.Vector; Partial : Boolean)
        := null;
      Media_Found : access procedure (Version : Stamp; Value : Viewer_Media.Lists.Vector; Partial : Boolean)
        := null;
      Layered : access procedure (Version : Stamp; Value : Viewer_Layers.Lists.Vector; Partial : Boolean)
        := null)
   is
      S : constant State_Access := App.Data;
      J : Job;

      --  Hand the signatures, attachments and media of a finished check to the callers.
      procedure Deliver_Checks is
         Failed : constant Boolean := J.Info.Result /= Success;
      begin
         if Signed /= null then
            Signed (J.Version, J.Signed, J.Signed_Partial or else Failed);
         end if;
         if Attached /= null then
            Attached (J.Version, J.Attached, J.Attached_Partial or else Failed);
         end if;
         if Media_Found /= null then
            Media_Found (J.Version, J.Media, J.Media_Partial or else Failed);
         end if;
         if Layered /= null then
            Layered (J.Version, J.Found_Layers, J.Layers_Partial or else Failed);
         end if;
      end Deliver_Checks;
      procedure Accept_Result (T : in out Tab) is
         Info : Snapshot renames T.Info;
         Id : constant Session_Id := Info.Version.Id;
         procedure Accept_Open is
         begin
            if T.Attempt /= J.Attempt then
               return;
            end if;
            if T.Owner = null and then Length (J.Owner.Path) > 0 and then not T.Again then
               for Existing of S.List loop
                  if Existing.Owner /= null and then Existing.Owner.Path = J.Owner.Path then
                     if S.Current = Id then
                        S.Current := Existing.Info.Version.Id;
                     end if;
                     Close (App, Id);
                     return;
                  end if;
               end loop;
            end if;
            Info.Busy := False;
            Info.Result := J.Info.Result;
            Info.Diagnostic := J.Info.Diagnostic;
            Info.Bad_Encryption := J.Info.Bad_Encryption;
            if Info.Result = Password_Required then
               Info.Password := (if J.Retry then Incorrect else Required);
            elsif Info.Result = Success then
               if not J.Owner.Doc.Source_Current then
                  Info.Result := IO_Error;
                  return;
               end if;
               Cancel (S, Id, False);
               Retire (S, Id);
               Drop (T.Owner);
               T.Owner := J.Owner;
               J.Owner := null;
               J.Info.Version := (Id => Id, Document => Info.Version.Document + 1, others => <>);
               Info := J.Info;
            elsif T.Owner = null then
               Info.Repairs := J.Info.Repairs;
            end if;
         end Accept_Open;

         procedure Accept_Text is
         begin
            if J.Owner = T.Owner and then J.Version.Document = Info.Version.Document
              and then not Cancellation.Is_Requested (J.Token)
            then
               Info.Repaired := Info.Repaired or else J.Info.Repaired;
               Info.Repairs := Info.Repairs or J.Info.Repairs;
               if Text_Ready = null then
                  return;
               end if;
               if J.Info.Result /= J.Reply.Code then
                  J.Reply := (Kind => J.Request.Kind, Code => J.Info.Result, others => <>);
               end if;
               Text_Ready (J.Version, J.Reply);
            end if;
         end Accept_Text;

         procedure Accept_Tile is
         begin
            if Info.Result in Success | Incomplete_Rendering and then not J.Tile.Image.Is_Empty then
               Remember (S, J);
               if Display /= null then
                  Display (J.Version, J.Tile.Request, J.Tile.Descriptor, J.Tile.Mapping, J.Tile.Image,
                           Info.Result, J.Tile.Flags, J.Tile.Fixed);
               end if;
            elsif Info.Result = Resource_Limit_Exceeded then
               Retire (S, Id);
            end if;
         end Accept_Tile;

         procedure Accept_View is
            Outcome : constant Pdflib.Status := J.Info.Result;
            --  Thumbnails and the details panel belong to the sidebar. Their
            --  failures reach Unavailable only, so one broken page never marks
            --  the whole tab as failed.
            Sidebar : constant Boolean := J.Tile = null and then (J.Full or else not J.Describing);

            procedure Deliver_Description is
            begin
               if Outcome = Success and then Geometry /= null then
                  Geometry (J.Version, J.Descriptor);
               end if;
               if Outcome = Success and then J.Full and then Details /= null then
                  Details (J.Version, J.Panel);
               end if;
            end Deliver_Description;

         begin
            if not Sidebar then
               Info.Result := Outcome;
               Info.Diagnostic := J.Info.Diagnostic;
            end if;
            Info.Repaired := Info.Repaired or else J.Info.Repaired;
            Info.Repairs := Info.Repairs or J.Info.Repairs;
            if Outcome /= Success and then Sidebar then
               if Unavailable /= null then
                  Unavailable (J.Version, J.Page, J.Full);
               end if;
               return;
            end if;
            if J.Describing then
               Deliver_Description;
            elsif J.Tile /= null then
               Accept_Tile;
            elsif Outcome = Success and then Receive /= null then
               Receive (J.Version, J.Page, J.Image.Width, J.Image.Height, J.Image.Bytes);
            end if;
         end Accept_View;
      begin
         if J.Opening then
            Accept_Open;
         elsif J.Owner = T.Owner and then (J.Invalid or else not T.Owner.Doc.Source_Current) then
            Invalidate (S, T);
         elsif J.Reading then
            Accept_Text;
         elsif J.Verifying then
            --  A signature check belongs to the document, not to a viewport.
            if J.Version.Document = Info.Version.Document and then not Cancellation.Is_Requested (J.Token) then
               Deliver_Checks;
            end if;
         elsif J.Version = Info.Version and then not Cancellation.Is_Requested (J.Token) then
            Accept_View;
         end if;
      end Accept_Result;
   begin
      if S = null then
         return;
      end if;
      for T of S.List loop
         if T.Owner /= null and then not T.Owner.File.Current then
            Invalidate (S, T);
         end if;
      end loop;
      for Pass in 1 .. 16 loop
         S.Channel.Collect (J);
         exit when J = null;
         declare
            I : constant Natural := Find (S, J.Version.Id);
         begin
            if I /= 0 then
               Accept_Result (S.List (I));
            end if;
         exception
            when others =>  --  AQ: audited exception boundary. Release job ownership if the observer raises.
               Release (S, J);
               raise;
         end;
         Release (S, J);
      end loop;
   end Poll;

   procedure Shutdown (App : in out Controller) is
      S : constant State_Access := App.Data;
      procedure Free is new Ada.Unchecked_Deallocation (Worker, Worker_Access);
      procedure Free is new Ada.Unchecked_Deallocation (State, State_Access);
   begin
      if S = null then
         return;
      end if;
      for T of S.List loop
         Close (App, T.Info.Version.Id);
      end loop;
      S.Channel.Stop;
      while S.Outstanding > 0 loop
         Poll (App);
         if S.Outstanding > 0 then
            delay 0.001;
         end if;
      end loop;
      for W of S.Workers loop
         if W /= null then
            while not W'Terminated loop
               delay 0.001;
            end loop;
            Free (W);
         end if;
      end loop;
      S.Library.Destroy;
      Free (App.Data);
   end Shutdown;
   overriding procedure Finalize (App : in out Controller) is
   begin
      Shutdown (App);
   end Finalize;
end Viewer_Sessions;
