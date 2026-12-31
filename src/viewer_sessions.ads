with Viewer_Details;
with Viewer_Signatures;
with Viewer_Attachments;
with Pdflib.Optional_Content;
with Viewer_Layers;
with Viewer_Media;
with Viewer_Text;
with Viewer_Layout;
with Pdflib.Rendering;
with Pdflib.Pages;
with Pdflib.Display_Lists;
with Ada.Finalization;
with Pdflib;
with Pdflib.Diagnostics;
with Pdflib.Security;

--  Single-controller session state. Only workers perform PDF operations.
package Viewer_Sessions is
   --  Process-wide tab identity. Zero denotes no tab.
   type Session_Id is range 0 .. Long_Long_Integer'Last;
   --  Monotone counter for one independently invalidated domain.
   type Generation is range 0 .. Long_Long_Integer'Last;
   --  Version stamp copied into every job and completion.
   type Stamp is record
      --  Owning tab.
      Id : Session_Id := 0;
      --  Installed source version.
      Document : Generation := 0;
      --  Visible viewport version.
      View : Generation := 0;
      --  Search version.
      Search : Generation := 0;
      --  Rendering settings version.
      Configuration : Generation := 0;
      --  Local state revision.
      Revision : Generation := 0;
   end record;
   --  Selected controller action.
   --  @enum Read_Page Render for on-screen reading.
   --  @enum Search_Page Locate text in the document.
   --  @enum Copy_Text Copy PDF text to the clipboard.
   --  @enum Export_Text Export PDF text to a user-selected file.
   --  @enum Expose_Selection Provide selection text outside the viewer.
   --  @enum Save_Quote Retain PDF text with a local annotation.
   --  @enum Fill_Form Enter values in form fields for a saved copy.
   --  @enum Print_Pages Print the document.
   --  @enum Accessible_Text Read document text through assistive technology.
   --  @enum Save_Position Save reading geometry.
   --  @enum Save_Note Save a user-authored note.
   --  @enum Save_Content Persist a content cache.
   --  @enum Retry_Password Submit another authentication attempt.
   --  @enum Reopen Stage a new candidate.
   --  @enum Close_Tab Release a session.
   type Action is
     (Read_Page, Search_Page, Copy_Text, Export_Text, Expose_Selection, Save_Quote, Fill_Form, Print_Pages,
      Accessible_Text, Save_Position, Save_Note, Save_Content, Retry_Password, Reopen, Close_Tab);
   --  Password input state, never containing text.
   --  @enum None No password requested.
   --  @enum Required Empty password did not authenticate.
   --  @enum Incorrect An explicit attempt failed.
   type Challenge is (None, Required, Incorrect);
   --  SHA-256 of the entire acquired file as lowercase hex, spaces when unavailable.
   subtype Fingerprint is String (1 .. 64);
   --  Repair diagnostics accumulated across all accepted queries.
   type Repair_Flags is array
     (Pdflib.Diagnostics.Code range Pdflib.Diagnostics.Xref_Reconstructed .. Pdflib.Diagnostics.Page_Tree_Rebuilt)
     of Boolean;
   --  Safe controller snapshot. No document data or borrowed references.
   --  @field Version Generation stamp.
   --  @field Size Original source length in bytes.
   --  @field Pages Number of pages available to the controller.
   --  @field Busy An open attempt is pending.
   --  @field Changed The installed source is stale.
   --  @field Repaired Opening or later access recovered damaged data.
   --  @field Bad_Encryption Invalid encryption metadata or encrypted content.
   --  @field Inconsistent Security permissions conflict with the document.
   --  @field Repair_Mode Repair setting used for the installed document.
   --  @field Password Authentication challenge.
   --  @field Result Last operation outcome.
   --  @field Digest Raw input fingerprint.
   --  @field Security Access reported by pdflib.
   --  @field Diagnostic Most recent worker diagnostic code.
   --  @field Repairs Accumulated structural recovery codes.
   type Snapshot is record
      Version : Stamp;
      Pages : Natural := 0;
      Size : Pdflib.Byte_Count := 0;
      Busy, Changed, Repaired, Inconsistent, Bad_Encryption : Boolean := False;
      Repair_Mode : Boolean := True;
      Password : Challenge := None;
      Result : Pdflib.Status := Pdflib.Invalid_State;
      Digest : Fingerprint := [others => ' '];
      Security : Pdflib.Security.Security_Info;
      Diagnostic : Pdflib.Diagnostics.Code := Pdflib.Diagnostics.No_Code;
      Repairs : Repair_Flags := [others => False];
   end record;
   --  Bounded masked entry. There is deliberately no text getter.
   type Secret is tagged limited private;
   --  Replace with up to 127 bytes of valid UTF-8. Invalid input clears the entry.
   --  @param Item Masked entry.
   --  @param Text Transient input.
   --  @param Accepted Whether the value was valid.
   procedure Set (Item : in out Secret; Text : String; Accepted : out Boolean);
   --  Clear all bytes, including unused capacity.
   --  @param Item Masked entry.
   procedure Clear (Item : in out Secret);
   --  Move an entry: Into gets From's text and From is cleared.
   --  @param From The entry given up.
   --  @param Into The entry that takes it, cleared first.
   procedure Move (From : in out Secret; Into : in out Secret);
   --  Lend the entry's text to Action for the length of the call, never returning it. Used only to open
   --  a document again, to save marks into it.
   --  @param Item Masked entry.
   --  @param Action Receives the UTF-8 text.
   procedure Use_Text (Item : Secret; Action : not null access procedure (Text : String));
   --  Masked character count.
   --  @param Item Masked entry.
   --  @return Number of Unicode scalar values.
   function Length (Item : Secret) return Natural;

   --  Append a Unicode scalar to the masked buffer without exposing existing text.
   --  @param Item Entry to edit.
   --  @param Value Typed scalar.
   procedure Type_Character (Item : in out Secret; Value : Wide_Wide_Character);
   --  Erase the last character.
   --  @param Item Entry to edit.
   procedure Backspace (Item : in out Secret);
   --  Safe widget display value. No clipboard or accessibility text is provided.
   --  @param Item Masked entry.
   --  @return One asterisk per scalar.
   function Mask (Item : Secret) return String;

   --  Owns three workers, a shared pdflib context and up to 32 tabs.
   type Controller is limited private;
   --  Start once with the trusted font directory.
   --  @param App Controller to start.
   --  @param Fonts Application font root.
   --  @param Result Initialization status.
   procedure Start (App : in out Controller; Fonts : String; Result : out Pdflib.Status);
   --  Admit an empty-password candidate or select an existing tab.
   --  @param App Started controller.
   --  @param Path User-selected local path.
   --  @param Id Selected identity or zero.
   --  @param Result Admission status.
   --  @param Repair Allow structural repair.
   --  @param Again Open a second session even when Path is already open.
   procedure Open
     (App : in out Controller; Path : String; Id : out Session_Id; Result : out Pdflib.Status;
      Repair : Boolean := True; Again : Boolean := False);
   --  Stage another open. The previous document survives a failed candidate.
   --  @param App Started controller.
   --  @param Id Existing tab.
   --  @param Repair New structural repair mode.
   --  @param Result Admission status.
   procedure Reload (App : in out Controller; Id : Session_Id; Repair : Boolean; Result : out Pdflib.Status);
   --  Submit a fresh attempt and wipe the entry even on rejection.
   --  @param App Started controller.
   --  @param Id Challenged tab.
   --  @param Input Masked entry consumed by this call.
   --  @param Result Admission status.
   procedure Answer (App : in out Controller; Id : Session_Id; Input : in out Secret'Class; Result : out Pdflib.Status);
   --  Cancel a candidate, including its password challenge.
   --  @param App Started controller.
   --  @param Id Tab to cancel.
   procedure Cancel_Open (App : in out Controller; Id : Session_Id);
   --  Inspect a tab. Unknown identities return an empty snapshot.
   --  @param App Controller.
   --  @param Id Requested tab.
   --  @return Current version and policy.
   function Inspect (App : Controller; Id : Session_Id) return Snapshot;
   --  Most recent active identity, after resolving aliases on the worker.
   --  @param App Controller.
   --  @return Selected tab or zero.
   function Selected (App : Controller) return Session_Id;
   --  Central permission gate for current documents.
   --  @param App Controller.
   --  @param Id Target tab.
   --  @param Command Operation to authorize.
   --  @return False for stale or unauthorized content.
   function Allowed (App : Controller; Id : Session_Id; Command : Action) return Boolean;
   --  Queue a strict thumbnail render.
   --  @param App Controller.
   --  @param Id Source tab.
   --  @param Page One-based page.
   --  @param Edge Maximum width and height in pixels.
   --  @param Result Admission status.
   --  @param Background Use a background worker.
   procedure Preview
     (App : in out Controller; Id : Session_Id; Page, Edge : Positive; Result : out Pdflib.Status;
      Background : Boolean := False);
   --  Fetch page geometry on a worker.
   --  @param Details Include the read-only information panel.
   --  @param App Controller.
   --  @param Id Source tab.
   --  @param Page Physical page.
   --  @param Result Admission status.
   procedure Describe
     (App : in out Controller; Id : Session_Id; Page : Positive; Result : out Pdflib.Status;
      Details : Boolean := False);
   --  Check the document's digital signatures and list its attachments and media, on a worker.
   --  The results go to Poll's Signed and Attached.
   --  @param App Owning controller.
   --  @param Id Tab.
   --  @param Anchors The certificates the user trusts, in DER.
   --  @param Result Admission status.
   --  @param System_Trust Trust this computer's certificate authorities as well.
   --  @param Online Fetch revocation data for trusted signers, which the user asked for.
   procedure Verify
     (App : in out Controller; Id : Session_Id; Anchors : Viewer_Signatures.Anchor_Lists.Vector;
      Result : out Pdflib.Status; System_Trust : Boolean := False; Online : Boolean := False);
   --  One tile in a fixed page grid. The view and annotation intent, opaque
   --  white background and sRGB output are invariant across this cache.
   --  @field Page Physical page.
   --  @field Column Zero-based horizontal cell.
   --  @field Row Zero-based vertical cell.
   --  @field Factor Logical zoom.
   --  @field Scale Framebuffer pixel ratio.
   --  @field Turn Additional clockwise degrees.
   --  @field Samples Antialiasing grid.
   --  @field Mode Explicit content completeness policy.
   --  @field Reduced Allow a display list decoded for this specific scale.
   type Tile_Request is record
      Page : Positive := 1;
      Column, Row : Natural := 0;
      Factor : Viewer_Layout.Zoom := 1.0;
      Scale : Viewer_Layout.Density := 1.0;
      Turn : Viewer_Layout.Rotation := 0;
      Samples : Pdflib.Rendering.Antialiasing := Pdflib.Rendering.Grid_4x4;
      Mode : Pdflib.Display_Lists.Build_Mode := Pdflib.Display_Lists.Strict;
      Reduced : Boolean := False;
   end record;
   --  Request immutable page pixels, reusing cached tiles or display lists.
   --  @param App Owning controller.
   --  @param Id Source tab.
   --  @param Request Exact page and rendering parameters.
   --  @param Result Admission status.
   --  @param Background Queue behind visible work.
   procedure Request_Tile
     (App : in out Controller; Id : Session_Id; Request : Tile_Request; Result : out Pdflib.Status;
      Background : Boolean := False);
   --  Invalidate old viewport completions.
   --  @param App Controller.
   --  @param Id Target tab.
   procedure Move_View (App : in out Controller; Id : Session_Id);
   --  Show and hide layers in every later page build of a tab: its pages,
   --  thumbnails and text. The rendering settings version moves on, so
   --  tiles and display lists built with other choices are not reused.
   --  @param App Controller.
   --  @param Id Target tab.
   --  @param Choices The user's layer choices.
   procedure Choose_Layers
     (App : in out Controller; Id : Session_Id; Choices : Pdflib.Optional_Content.Layer_Choices);
   --  Submit a new query or selection and supersede its previous request.
   --  @param App Controller.
   --  @param Id Target tab.
   --  @param Item Text operation.
   --  @param Result Admission status.
   procedure Request_Text
     (App : in out Controller; Id : Session_Id; Item : Viewer_Text.Request; Result : out Pdflib.Status);
   --  Cancel a pending text operation independently of the viewport.
   --  @param App Controller.
   --  @param Id Target tab.
   --  @param Kind Operation to discard.
   procedure Cancel_Text (App : in out Controller; Id : Session_Id; Kind : Viewer_Text.Operation);
   --  Process completed work on the controller thread. Pixels are borrowed for
   --  the duration of Receive. The callback must not reenter the controller.
   --  @param App Controller.
   --  @param Receive Optional consumer of accepted RGBA previews.
   --  @param Display Borrow the requested tile only during this callback.
   --    Fixed signals unsafe ordinary hit testing for fixed appearance text.
   --  @param Details Receive navigation and document information.
   --  @param Unavailable Failed sidebar request, with its page and section.
   --  @param Geometry Receive a page description from a worker.
   --  @param Text_Ready Accepted search, selection or accessibility result.
   --  @param Signed The checked signatures of a document, and whether the check was incomplete.
   --  @param Attached The attachments of a document, and whether the listing was incomplete.
   --  @param Media_Found The sound and video of a document, and whether the listing was incomplete.
   --  @param Layered The layers of a document, and whether the listing was incomplete.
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
        := null);
   --  Outstanding requests, including unpublished results.
   --  @param App Controller.
   --  @return Number of leases held by jobs.
   function Pending (App : Controller) return Natural;
   --  Runtime accounting for the controller and library.
   --  @field Workers Number of currently executing workers.
   --  @field Drawing Number of workers inside a rendering call.
   --  @field Peak Highest worker concurrency in this controller.
   --  @field Admitted Active library operations.
   --  @field Library_Bytes Live bytes reported by the shared context.
   --  @field Preview_Bytes Reserved thumbnail and transfer storage.
   --  @field List_Hits Number of jobs reusing an existing display list.
   --  @field Tile_Hits Number of jobs reusing exact pixels.
   --  @field Resident_Tiles Number of occupied pixel cache slots.
   type Usage is record
      Workers, Drawing, Peak, Admitted : Natural := 0;
      Library_Bytes : Pdflib.Byte_Count := 0;
      Preview_Bytes : Natural := 0;
      List_Hits, Tile_Hits, Resident_Tiles : Natural := 0;
   end record;
   --  Read current usage without waiting for completion.
   --  @param App Controller.
   --  @return Zero for a stopped controller.
   function Resources (App : Controller) return Usage;
   --  Release a tab and cancel all of its outstanding work.
   --  @param App Controller.
   --  @param Id Target tab.
   procedure Close (App : in out Controller; Id : Session_Id);
   --  Cancel, collect, join and release resources. Idempotent.
   --  @param App Controller.
   procedure Shutdown (App : in out Controller);
private
   type Secret is new Ada.Finalization.Limited_Controlled with record
      Bytes : String (1 .. 127) := [others => ASCII.NUL];
      Used, Characters : Natural := 0;
   end record;
   --  Scrub unused credentials on scope exit.
   --  @param Item Entry leaving scope.
   overriding procedure Finalize (Item : in out Secret);
   type State;
   type State_Access is access State;
   type Controller is new Ada.Finalization.Limited_Controlled with record
      Data : State_Access;
   end record;
   --  Stop workers before finalizing state.
   --  @param App Controller leaving scope.
   overriding procedure Finalize (App : in out Controller);
end Viewer_Sessions;
