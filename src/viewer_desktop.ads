with Ada.Strings.Unbounded;
with Guikit.Draw;
with Glfw.Input.Keys;
with Viewer_Sessions;
with Viewer_Chooser;

--  Event and render thread for PDF tabs.
package Viewer_Desktop is
   --  Pointer action for input playback.
   --  @enum Idle No pointer event.
   --  @enum Down Left press.
   --  @enum Move Pointer movement.
   --  @enum Up Left release.
   --  @enum Wheel Scroll offsets.
   type Pointer_Action is (Idle, Down, Move, Up, Wheel);
   --  Input to send after observing a settled headless frame.
   --  @field Key Keyboard event.
   --  @field Primary Platform command modifier.
   --  @field Shift Shift modifier.
   --  @field Alt Alternate modifier.
   --  @field Character_Input Unicode character.
   --  @field Pointer Pointer action.
   --  @field X Horizontal coordinate or wheel steps.
   --  @field Y Vertical coordinate or wheel steps.
   --  @field Focus_Node Accessibility node to focus.
   --  @field Activate Accessibility node to activate.
   --  @field Select_Node Accessibility node to select.
   --  @field Drop_Path A single file delivered through the desktop drop receiver.
   --  @field Stop Finish the inspection.
   --  @field Window The open window the input goes to, which takes the keyboard; 0 for the one that has it.
   type Input is record
      Key : Glfw.Input.Keys.Key := Glfw.Input.Keys.Unknown;
      Primary, Shift, Alt : Boolean := False;
      Character_Input : Wide_Wide_Character := Wide_Wide_Character'Val (0);
      Pointer : Pointer_Action := Idle;
      X, Y : Integer := 0;
      Focus_Node, Activate, Select_Node : Natural := 0;
      Drop_Path : Ada.Strings.Unbounded.Unbounded_String;
      Stop : Boolean := False;
      Window : Natural := 0;
   end record;
   --  Draw the reader and handle input, or verify its frame without a display.
   --  @param Files User-selected paths.
   --  @param Text Localized message lookup.
   --  @param Headless Build a frame without a window.
   --  @param Smoke Require framebuffer readback.
   --  @param Set_Locale Update the caller's message resolver.
   --  @param Observe_Tree Inspect the same nodes published to the live accessibility session.
   --  @param Source_Target SyncTeX target LINE:FILE to show in the first file once its SyncTeX file is read.
   --  @param Observe_Windows Told before each headless inspection how many windows are open and which
   --    has the keyboard.
   --  @param State_Directory Explicit private store for isolated tests. Headless defaults disable storage.
   --  @param Observe Headless inspection callback. Receives the active tab,
   --    physical page, number of quads and readback check, and may send input.
   --  @return Success of the requested run.
   function Show
     (Files : Viewer_Chooser.Paths.Vector; Text : not null access function (Key : String) return String;
      Headless, Smoke : Boolean;
      Observe : access procedure
        (Active : Viewer_Sessions.Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Input) := null;
      State_Directory : String := "";
      Set_Locale : access procedure (Code : String) := null;
      Observe_Tree : access procedure (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) := null;
      Source_Target : String := "";
      Observe_Windows : access procedure (Open, Focused : Natural) := null)
      return Boolean;
end Viewer_Desktop;
