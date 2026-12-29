with Ada.Containers.Ordered_Maps;
with Guikit.Mirroring;
with Guikit.Layout;
with Guikit.Segmented;
with Guikit.Settings_Panel;
with Glfw.Input.Keys.Codes;
with Viewer_Settings_Form;
with Glfw.Windows.Native;
with Guikit.Accessibility.Session;
with A11y.Hosts;
with A11y.Results;
with Ada.Characters.Handling;
with Messages.Program_Locale;
with Viewer_Files;
with Viewer_State;
with Viewer_Settings;
with Ada.Strings.Wide_Wide_Unbounded;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Pdflib.Search;
with Viewer_Highlights;
with Viewer_Text;
with Glfw.Windows.Clipboard;
with Guikit.Shared_Bytes;
with Hostkit.Process;
with Pdflib.Navigation;
with Viewer_Details;
with Viewer_Drawings;
with Ada.Directories;
with Ada.Real_Time; use Ada.Real_Time;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Glfw.Input.Mouse;
with Glfw.Open_Requests;
with Glfw.Windows.Drop.Paths;
with Glfw.Windows.Full_Screen;
with Guikit.Draw; use Guikit.Draw;
with Guikit.Text;
with Guikit.Fonts;
with Guikit.Utf8;
with Guikit.Widgets;
with Viewer_Icons;
with Guikit.Vulkan;
with Hostkit.Host;
with Hostkit.Resources;
with Pdflib; use Pdflib;
with Pdflib.Diagnostics;
with Pdflib.Geometry;
with Pdflib.Pages;
with Pdflib.Rendering;
with Viewer_Images;
with Viewer_Measure;
with Viewer_Magnifier;
with Viewer_Limits;
with Viewer_Speech;
with Viewer_Signatures;
with Viewer_Attachments;
with Viewer_Trust;
with Pdflib.Signatures;
with Viewer_Snapshots;
with Viewer_Copies;
with Pdflib.Annotation_Copies;
with Pdflib.Page_Copies;
with Pdflib.Page_Copies.Redactions;
with Viewer_Outline_Edits;
with Viewer_Compare;
with Viewer_Media;
with Viewer_Media.Preparing;
with Viewer_Players;
with Pdflib.Forms;
with Viewer_Page_Files;
with Viewer_Page_Copies;
with Viewer_Redactions;
with Viewer_Compactions;
with Viewer_Signing;
with Viewer_SyncTeX.Loader;
with Viewer_Layout; use Viewer_Layout;

package body Viewer_Desktop is
   use Viewer_Sessions;
   package Access_Session renames Guikit.Accessibility.Session;
   package Config renames Viewer_Settings;
   use type Config.Language, Config.Action;
   use type A11y.Hosts.Request_Kind, A11y.Results.Status_Code;
   package UTF renames Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
   function Clean (S : String) return String is
   begin
      declare
         Input : Wide_Wide_String := UTF.Decode (S);
      begin
         for C of Input loop
            if Wide_Wide_Character'Pos (C) in 0 .. 31 | 127 .. 159 | 16#2028# .. 16#202E# | 16#2066# .. 16#2069# then
               C := ' ';
            end if;
         end loop;
         return UTF.Encode (Input);
      end;
   exception
      when Ada.Strings.UTF_Encoding.Encoding_Error => return UTF.Encode ([1 => Wide_Wide_Character'Val (16#FFFD#)]);
   end Clean;
   package VT renames Viewer_Text;
   package Local renames Viewer_State;
   use type Local.Outcome, Local.Mark_Kind, Local.Position;
   package Wide renames Ada.Strings.Wide_Wide_Unbounded;
   use type VT.Operation;
   package W renames Glfw.Windows;
   package K renames Glfw.Input.Keys;
   package Mouse renames Glfw.Input.Mouse;
   package Paths renames W.Drop.Paths;
   package GPU renames Guikit.Vulkan;
   use type K.Action, K.Key, Mouse.Button, Glfw.Input.Button_State, Hostkit.Host.Kind, Glfw.Size;
   use type GPU.Vulkan_Status;
   type Inbox is new Paths.Receiver with record
      Pending : Paths.Path_Vectors.Vector;
   end record;
   overriding procedure Receive (Into : in out Inbox; Dropped : Paths.Path_Vectors.Vector) is
   begin
      for Path of Dropped loop
         exit when Into.Pending.Last_Index >= 33;
         Into.Pending.Append (Path);
      end loop;
   end Receive;
   type Event is record
      Key : K.Key := K.Unknown;
      Primary, Shift, Click : Boolean := False;
      Alt : Boolean := False;
      Dragging, Released : Boolean := False;
      X, Y, DX, DY : Integer := 0;
      Char : Wide_Wide_Character := Wide_Wide_Character'Val (0);
   end record;
   type Events is array (1 .. 128) of Event;
   --  The toolbar's height in pixels, and how long the pointer rests on a toolbar button before its tooltip shows.
   Toolbar_Band : constant := 40;
   Tip_Delay : constant Time_Span := Milliseconds (500);
   type Window is new W.Window with record
      Drops : aliased Inbox;
      Saved : W.Full_Screen.Windowed_Place;
      Input : Events;
      Count : Natural := 0;
      X, Y : Integer := 0;
      Pressed, Overflow : Boolean := False;
      Dirty : Boolean := True;
      Track : Boolean := False;
      Pen : Boolean := False;
      --  A tab is held on the tab bar, so letting go of the button is reported.
      Hold : Boolean := False;
      --  The pointer is over the window, so a toolbar button under it shows it.
      Inside : Boolean := False;
      --  When the pointer last moved, and whether the tooltip for where it rests has been asked for.
      Rest : Time := Time_First;
      Tipped : Boolean := False;
   end record;
   overriding procedure Refresh (Object : not null access Window);
   overriding procedure Key_Changed
     (Object : not null access Window; Key : K.Key; Scancode : K.Scancode; Action : K.Action; Mods : K.Modifiers);
   overriding procedure Character_Entered (Object : not null access Window; Char : Wide_Wide_Character);
   overriding procedure Mouse_Position_Changed (Object : not null access Window; X, Y : Mouse.Coordinate);
   overriding procedure Mouse_Entered (Object : not null access Window; Action : Mouse.Enter_Action);
   overriding procedure Mouse_Button_Changed
     (Object : not null access Window; Button : Mouse.Button; State : Glfw.Input.Button_State; Mods : K.Modifiers);
   overriding procedure Mouse_Scrolled (Object : not null access Window; X, Y : Mouse.Scroll_Offset);

   procedure Enqueue (Object : not null access Window; E : Event) is
   begin
      if Object.Count < Object.Input'Last then
         Object.Count := Object.Count + 1;
         Object.Input (Object.Count) := E;
      else
         Object.Overflow := True;
      end if;
      Object.Dirty := True;
   end Enqueue;
   overriding procedure Refresh (Object : not null access Window) is
   begin
      Object.Dirty := True;
   end Refresh;
   overriding procedure Key_Changed
     (Object : not null access Window; Key : K.Key; Scancode : K.Scancode; Action : K.Action; Mods : K.Modifiers)
   is
      pragma Unreferenced (Scancode);
   begin
      if Action /= K.Release and then (Key /= K.Enter or else Action = K.Press) then
         Enqueue (Object, (Key, (if Hostkit.Host.Current = Hostkit.Host.MacOS then Mods.Super else Mods.Control),
                           Mods.Shift, False, Mods.Alt, False, False, Object.X, Object.Y, others => <>));
      end if;
   end Key_Changed;
   overriding procedure Character_Entered (Object : not null access Window; Char : Wide_Wide_Character) is
   begin
      Enqueue (Object, (Char => Char, others => <>));
   end Character_Entered;
   overriding procedure Mouse_Position_Changed (Object : not null access Window; X, Y : Mouse.Coordinate) is
   begin
      if Object.Pressed then
         Enqueue (Object, (Dragging => True, X => Integer (X), Y => Integer (Y),
                           DX => Integer (X) - Object.X,
                           DY => Integer (Y) - Object.Y, others => <>));
      end if;
      --  The toolbar is at most Toolbar_Band points high whatever the pixel density, so a move in or out of it
      --  redraws its hover and drops a tooltip shown.
      if Object.Track or else Object.Tipped or else Object.Y < Toolbar_Band or else Integer (Y) < Toolbar_Band then
         Object.Dirty := True;
      end if;
      Object.X := Integer (X);
      Object.Y := Integer (Y);
      Object.Inside := True;
      Object.Rest := Clock;
      Object.Tipped := False;
   end Mouse_Position_Changed;
   overriding procedure Mouse_Entered (Object : not null access Window; Action : Mouse.Enter_Action) is
      use type Mouse.Enter_Action;
   begin
      Object.Inside := Action = Mouse.Entering;
      Object.Dirty := True;
   end Mouse_Entered;
   overriding procedure Mouse_Button_Changed
     (Object : not null access Window; Button : Mouse.Button; State : Glfw.Input.Button_State; Mods : K.Modifiers)
   is
   begin
      if Button = Mouse.Left_Button then
         Object.Pressed := State = Glfw.Input.Pressed;
         if Object.Pressed then
            Enqueue (Object, (Click => True, Shift => Mods.Shift, X => Object.X, Y => Object.Y,
                              Primary => (if Hostkit.Host.Current = Hostkit.Host.MacOS then Mods.Super
                                          else Mods.Control), others => <>));
         elsif Object.Pen or else Object.Hold then
            Enqueue (Object, (Released => True, X => Object.X, Y => Object.Y, others => <>));
         end if;
      end if;
   end Mouse_Button_Changed;
   overriding procedure Mouse_Scrolled (Object : not null access Window; X, Y : Mouse.Scroll_Offset) is
   begin
      Enqueue (Object, (DX => Integer (Float (X) * 64.0), DY => Integer (Float (Y) * 64.0), others => <>));
   end Mouse_Scrolled;

   --  The tab bar along the window's top, as in Files, and the toolbar under it; the page area starts below both.
   Tab_Bar_Height : constant := 32;
   Toolbar_Top : constant := Tab_Bar_Height;
   --  Each tab's width, about seven text lines as in Files, and the room before its name and after it.
   Tab_Span : constant Positive := 154;
   Tab_Inset : constant := 11;
   --  Where a tab's close button sits: a square a text line wide, near the tab's end.
   type Close_Place is record
      X, Y, Size : Natural := 0;
   end record;
   --  The close button of the tab whose left edge is at Tab_X.
   function Close_Of (Tab_X : Natural) return Close_Place is
     ((X => Tab_X + Tab_Span - 22 - 6, Y => (Tab_Bar_Height - 22) / 2, Size => 22));

   type Mode is (Single, Spread, Continuous, Continuous_Spread);
   type Fit_Mode is (Whole, Across, Free);
   type Command is
     (Menu, Choose, Go_To, Go_Back, Go_Forward, Show_Info,
      Bookmark_Page, Add_Note, Mark_Text, Browse_Marks, Export_JSON, Export_MD, Export_PDF, Export_Page, Save_Copy,
      Arrange_Pages, Merge_PDF, Save_Attachment, Trust_Certificate, Trusted_List, Forget_Trust, Reset_Marks,
      Forget_State, Clear_Recent, Recent_Files, Edit_Annotation, Remove_Annotation, Restore_Annotation,
      Recolour_Annotation, Save_In_Place, Save_Pages_In_Place, Crop_Pages, Remove_Crops, Add_Outline_Entry,
      Rename_Outline_Entry, Remove_Outline_Entry, Point_Outline_Entry, Turn_Page_In_Copies, Leave_Out_Page,
      Insert_Blank_Page, Remove_Blank_Pages, Redact_Areas, Remove_Redactions, Split_PDF, Save_Redacted, Save_Smaller,
      Save_Smaller_Lossless, Sign_Copy, Change_Theme,
      Change_Language, Shortcuts, Show_Settings, Reset_Settings,
      Find_Text, Next_Match, Previous_Match, Select_Page, Copy_Selection,
      Previous_Page, Next_Page, Smaller, Larger, Fit_Page, Fit_Width, Rotate_Left, Rotate_Right,
      Switch_Mode, Toggle_Sidebar, Full_Screen, Focus, Switch_Pane, Next_Tab, Previous_Tab, Close_Tab, Reload,
      New_Window, Move_To_Window, Close_Window, Move_Tab_Left, Move_Tab_Right,
      Actual_Size, Zoom_Percent, Toggle_Cover, Show_Results, Show_Outline, Show_Annotations,
      Show_Local, Show_Thumbnails, Show_Overview, Toggle_Reload, Toggle_Dark, Toggle_System_Trust, Check_Online,
      Toggle_Auto_Revocation, Print_Document, Compare_Documents, Play_Media, Pause_Media, Stop_Media,
      Present, Measure, Magnify, Read_Aloud, Copy_Region,
      Split_View, Draw_Ink, Draw_Highlighter, Draw_Rectangle, Draw_Ellipse, Add_Text_Box, Draw_Line, Draw_Arrow,
      Draw_Polygon, Add_Stamp, Adjust_Drawings,
      Pen_Color, Pen_Width,
      Undo_Mark, Redo_Mark, Quit);
   type Section is (Thumbnails, Details, Contents, Annotations, Marks, Results, Changes);
   type Location is record
      Page : Positive := 1;
      Factor : Zoom := 1.0;
      Sizing : Fit_Mode := Whole;
      Layout : Mode := Single;
      Turn : Rotation := 0;
      X, Y : Long_Float := 0.0;
   end record;
   type Trail is array (1 .. 128) of Location;
   type History is record
      Items : Trail;
      Count : Natural := 0;
   end record;
   type Reading is record
      Query : VT.Request;
      Hits : VT.Matches.Vector;
      Chosen, Failed_Page : Natural := 0;
      Scanning, In_Flight, Partial, Complete, Reveal, More : Boolean := False;
      Selection : VT.Reply;
      Selecting, Center : Boolean := False;
      Notice : Unbounded_String;
   end record;
   --  Form field values entered in a tab, by field name, UTF-8.
   package Fill_Maps is new Ada.Containers.Ordered_Maps (Unbounded_String, Unbounded_String);
   type View is record
      Fills : Fill_Maps.Map;
      --  The order the thumbnails were dragged into, every page once, or empty for the document's own order.
      Order : Pdflib.Page_Copies.Choice_Vectors.Vector;
      --  The pages given a crop box for new PDFs, each once, with Cropped set.
      Crops : Pdflib.Page_Copies.Choice_Vectors.Vector;
      --  The pages new PDFs leave out.
      Left_Out : Viewer_Page_Copies.Page_Sets.Set;
      --  The blank pages new PDFs put after pages, by page.
      Blanks : Viewer_Page_Copies.Blank_Counts.Map;
      --  The areas marked for a redacted copy, in canonical page space; kept in the tab only.
      Redactions : Pdflib.Page_Copies.Redactions.Area_Vectors.Vector;
      --  The outline as edited for new PDFs, once Outline_Edited.
      Outline_Edit : Viewer_Outline_Edits.Item_Vectors.Vector;
      Outline_Edited : Boolean := False;
      --  The changes from the last comparison with another version, and that version's path.
      Changes : Viewer_Compare.Change_Vectors.Vector;
      Compared : Unbounded_String;
      --  The document's sound and video.
      Media : Viewer_Media.Lists.Vector;
      Spoken_Page : Natural := 0;
      Spoken : Unbounded_String;
      Reader : Reading;
      Slot : Natural := 0;
      Source : Unbounded_String;
      Restored : Boolean := False;
      Past, Future : History;
      Panel : Viewer_Details.Panel;
      Signatures, Files : Viewer_Details.Rows.Vector;
      Signed_Document : Viewer_Sessions.Generation := 0;
      Row : Positive := 1;
      --  The sidebar's first thumbnail position, or 0 to follow the page; the page it last followed; whether its
      --  arrows move through the thumbnails; and the page overview's first row and chosen position.
      Thumb_Start, Thumb_Seen, Grid_Top, Grid_Pick : Natural := 0;
      Thumb_Keys : Boolean := False;
      Id : Session_Id := 0;
      Generation : Viewer_Sessions.Generation := 0;
      Name : Unbounded_String;
      Page : Positive := 1;
      Factor : Zoom := 1.0;
      Sizing : Fit_Mode := Whole;
      Layout : Mode := Single;
      Turn : Rotation := 0;
      X, Y : Long_Float := 0.0;
      Mapping : Placement;
      Pinned : Boolean := False;
      Anchor_Point, Target : Geometry.Point;
      Failed, Fixed : Boolean := False;
      Warnings : Diagnostics.Quality_Flags := Diagnostics.No_Flags;
      --  Automatic reload of a changed file: the page to return to, the
      --  attempts made and when the next one is due.
      Keep_Page, Reload_Tries : Natural := 0;
      Reload_At : Ada.Real_Time.Time := Ada.Real_Time.Time_First;
   end record;
   type Views is array (1 .. 32) of View;
   type Description is record
      Id : Session_Id := 0;
      Document : Generation := 0;
      Page : Pages.Page_Descriptor;
   end record;
   type Descriptions is array (1 .. 128) of Description;
   type Button is record
      X, Y, Width, Height : Natural;
      Op : Command;
   end record;
   type Buttons is array (1 .. 64) of Button;

   --  The sidebar's title band, as Files heads its folder tree, the line its rows start at under the band's line,
   --  and the band's close button at its right end, which hides the sidebar.
   Side_Title : constant := 36;
   Side_Rows : constant := 76 + Side_Title + 1;
   function Side_Close (Side : Natural) return Guikit.Layout.Close_Button_Layout is
     (Guikit.Layout.Panel_Close_Button (0, 76, Side, Side_Title, 22));

   --  The bottom bar's zoom slider as Files draws its own: its width and the room at each end of its track.
   Slider_Span : constant := 132;
   Slider_Pad : constant := 13;
   --  The catalog key naming a page layout, and the toolbar's icon picturing it.
   function Layout_Key (M : Mode) return String is
     (case M is
         when Single => "single", when Spread => "spread", when Continuous => "continuous",
         when Continuous_Spread => "continuous_spread");
   function Layout_Icon (M : Mode) return String is
     (if M = Continuous_Spread then "continuous-spread" else Layout_Key (M));
   --  The page layouts as the cells of the bottom bar's switcher, as Files has its views: each names its layout to a
   --  screen reader and to its tooltip, and shows a picture of it, dimmed when the layout cannot be changed.
   function Layout_Segments
     (Text : not null access function (Key : String) return String; Enabled : Boolean := True)
      return Guikit.Segmented.Segment_Vectors.Vector
   is
   begin
      return Result : Guikit.Segmented.Segment_Vectors.Vector do
         for M in Mode loop
            Result.Append (Guikit.Segmented.Segment'
              (Label => To_Unbounded_String (Text (Layout_Key (M))),
               Tooltip => To_Unbounded_String (Text (Layout_Key (M))), Enabled => Enabled, Pictured => True));
         end loop;
      end return;
   end Layout_Segments;

   --  The system's faces for what the bundled DejaVu Sans lacks, such as Urdu's heh goal and yeh barree.
   function Fallback_Faces return Guikit.Text.Font_Path_Vectors.Vector is
     (Guikit.Fonts.Fallback_Font_Paths (Hostkit.Resources.Beside_Executable ("share/fonts/DejaVuSans.ttf")));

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
      return Boolean is separate;
end Viewer_Desktop;
