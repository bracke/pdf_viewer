with Ada.Containers.Ordered_Maps;
with Ada.Containers.Vectors;
with Guikit.Mirroring;
with Guikit.Layout;
with Guikit.Segmented;
with Guikit.Command_Palette;
with Guikit.Item_Grid;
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
with Viewer_Window;
with Viewer_State;
with Viewer_Settings;
with Ada.Strings.Wide_Wide_Unbounded;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Pdflib.Optional_Content;
with Pdflib.Search;
with Viewer_Highlights;
with Viewer_Text;
with Viewer_Document_Files;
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
with Viewer_Picture_Preview;
with Viewer_Signature_Picture;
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
with Viewer_Layers;
with Viewer_Media;
with Viewer_Media.Preparing;
with Viewer_Players;
with Pdflib.Forms;
with Viewer_Page_Files;
with Viewer_Page_Copies;
with Viewer_Exchange;
with Viewer_Redactions;
with Viewer_Compactions;
with Viewer_Comment_Summary;
with Viewer_Flattenings;
with Viewer_Linearizations;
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
   --  Windows are allocated at the library level: guikit keeps their drop receivers past any one call.
   type Window_Access is access Window;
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
      Bookmark_Page, Add_Note, Mark_Text, Browse_Marks, Export_JSON, Export_MD, Export_PDF, Export_Page,
      Export_All_Pages, Export_Text, Save_Copy,
      Arrange_Pages, Merge_PDF, Save_Attachment, Trust_Certificate, Trusted_List, Forget_Trust, Reset_Marks,
      Forget_State, Clear_Recent, Recent_Files, Edit_Annotation, Remove_Annotation, Restore_Annotation, Retarget_Link,
      Recolour_Annotation, Reply_Comment, Set_Review_Status, Set_Note_Icon, Filter_Comments, Sort_Comments,
      Save_In_Place,
      Save_Pages_In_Place,
      Crop_Pages,
      Remove_Crops,
      Add_Outline_Entry,
      Rename_Outline_Entry, Remove_Outline_Entry, Point_Outline_Entry, Turn_Page_In_Copies, Leave_Out_Page,
      Insert_Blank_Page, Remove_Blank_Pages, Redact_Areas, Remove_Redactions, Split_PDF, Save_Redacted, Save_Smaller,
      Save_Smaller_Lossless, Save_Flattened, Save_Linearized, Save_Summary, Save_Summary_Pages, Save_Archival,
      Check_Archival, Check_Accessibility,
      Save_Accessible, Save_Properties, Pictures_To_PDF, Attach_File, Set_Page_Labels, Add_Link, Add_Text_Field,
      Add_Check_Box, Add_Radio_Button, Add_Drop_Down, Add_Signature_Field, Remove_Attachment,
      Search_Folder,
      Batch_Copies,
      Sign_Copy,
      Protect_Copy, Unprotect_Copy, Stamp_Footer,
      Stamp_Header,
      Stamp_Watermark,
      Stamp_Bates, Stamp_Picture, Sign_With_Picture, Choose_Signature, Draw_Signature, Type_Signature, Export_Comments,
      Import_Comments, Change_Theme,
      Change_Language, Shortcuts, Show_Settings, Reset_Settings,
      Find_Text, Next_Match, Previous_Match, Select_Page, Copy_Selection,
      Previous_Page, Next_Page, Smaller, Larger, Fit_Page, Fit_Width, Rotate_Left, Rotate_Right,
      Switch_Mode, Toggle_Sidebar, Full_Screen, Focus, Switch_Pane, Next_Tab, Previous_Tab, Close_Tab, Reload,
      New_Window, Move_To_Window, Close_Window, Move_Tab_Left, Move_Tab_Right,
      Actual_Size, Zoom_Percent, Toggle_Cover, Show_Results, Show_Outline, Show_Annotations,
      Show_Local, Show_Thumbnails, Show_Overview, Toggle_Reload, Toggle_Dark, Toggle_System_Trust, Check_Online,
      Toggle_Auto_Revocation, Print_Document, Compare_Documents, Play_Media, Pause_Media, Stop_Media,
      Present, Measure, Magnify, Read_Aloud, Reflow_View, Copy_Region,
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
   --  The order of the comments in Details and Annotations: as the page lists them, or by author, date (newest
   --  first), kind or review status, each reply staying under what it answers.
   type Comment_Order is (In_Page_Order, By_Author, By_Date, By_Kind, By_Status);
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
      --  The document's layers as the user switched them, and the document version they were listed for.
      Layers : Viewer_Layers.Lists.Vector;
      Layers_Document : Viewer_Sessions.Generation := 0;
      Spoken_Page : Natural := 0;
      Spoken : Unbounded_String;
      --  The page's text rewrapped to the window: whether it is shown, the page laid out (0 none asked for), its
      --  layout once it is in, and the first row shown.
      Reflowing : Boolean := False;
      Reflow_Page, Reflow_Top : Natural := 0;
      Reflow_Ready : Boolean := False;
      Reflow : Viewer_Document_Files.Document;
      Reader : Reading;
      Slot : Natural := 0;
      Source : Unbounded_String;
      Restored : Boolean := False;
      --  The page to show once the document is open, such as a folder search's hit; 0 for the saved one.
      Wanted : Natural := 0;
      Past, Future : History;
      Panel : Viewer_Details.Panel;
      Signatures, Files : Viewer_Details.Rows.Vector;
      Signed_Document : Viewer_Sessions.Generation := 0;
      Row : Positive := 1;
      --  The comment filter (UTF-8): only annotations whose kind, author, status or text holds it are listed, in
      --  Details and Annotations; empty for all.
      Comment_Filter : Unbounded_String;
      --  The order of the comments in Details and Annotations.
      Comment_Sort : Comment_Order := In_Page_Order;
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

   --  The information pane's width as Files sizes its own: sixteen lines' worth, or a quarter of the window if that
   --  is more, but never more than half of it; and the room between its edge and its text.
   function Info_Pane_Width (Width : Natural) return Natural is (Natural'Min (Width / 2, Natural'Max (Width / 4, 352)));
   Info_Pad : constant := 10;
   function Info_Close (X, DX, Top : Natural) return Guikit.Layout.Close_Button_Layout is
     (Guikit.Layout.Panel_Close_Button (X, Top, DX, 36, 22));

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

   --  The command each digit and Alt letter shortcut action runs.
   Bound : constant array (Config.Action) of Command :=
     [Config.Unassigned => Menu,
      Config.Open_File => Choose,
      Config.Search => Find_Text,
      Config.Bookmark => Bookmark_Page,
      Config.Add_Note => Add_Note,
      Config.Highlight => Mark_Text,
      Config.Show_Marks => Browse_Marks,
      Config.Export_JSON => Export_JSON,
      Config.Export_MD => Export_MD,
      Config.Export_PDF => Export_PDF,
      Config.Export_Page => Export_Page,
      Config.Export_All_Pages => Export_All_Pages,
      Config.Export_Text => Export_Text,
      Config.Save_Copy => Save_Copy,
      Config.Save_Attachment => Save_Attachment,
      Config.Trust_Certificate => Trust_Certificate,
      Config.Trusted_List => Trusted_List,
      Config.Forget_Trust => Forget_Trust,
      Config.Information => Show_Info,
      Config.Actual_Size => Actual_Size,
      Config.Zoom_Percent => Zoom_Percent,
      Config.Toggle_Cover => Toggle_Cover,
      Config.Show_Results => Show_Results,
      Config.Show_Outline => Show_Outline,
      Config.Show_Annotations => Show_Annotations,
      Config.Show_Local => Show_Local,
      Config.Show_Thumbnails => Show_Thumbnails,
      Config.Fit_Page => Fit_Page,
      Config.Fit_Width => Fit_Width,
      Config.Larger => Larger,
      Config.Smaller => Smaller,
      Config.Rotate_Left => Rotate_Left,
      Config.Rotate_Right => Rotate_Right,
      Config.Go_To => Go_To,
      Config.Go_Back => Go_Back,
      Config.Go_Forward => Go_Forward,
      Config.Next_Page => Next_Page,
      Config.Previous_Page => Previous_Page,
      Config.Next_Tab => Next_Tab,
      Config.Previous_Tab => Previous_Tab,
      Config.Close_Tab => Close_Tab,
      Config.Switch_Mode => Switch_Mode,
      Config.Toggle_Sidebar => Toggle_Sidebar,
      Config.Full_Screen => Full_Screen,
      Config.Focus => Focus,
      Config.Next_Match => Next_Match,
      Config.Previous_Match => Previous_Match,
      Config.Copy_Selection => Copy_Selection,
      Config.Select_Page => Select_Page,
      Config.Change_Theme => Change_Theme,
      Config.Change_Language => Change_Language,
      Config.Show_Settings => Show_Settings, Config.Reset_Settings => Reset_Settings,
      Config.Show_Overview => Show_Overview,
      Config.Recent_Files => Recent_Files,
      Config.Reload => Reload,
      Config.Toggle_Reload => Toggle_Reload,
      Config.Toggle_Dark => Toggle_Dark,
      Config.Toggle_System_Trust => Toggle_System_Trust,
      Config.Check_Online => Check_Online,
      Config.Toggle_Auto_Revocation => Toggle_Auto_Revocation,
      Config.Print_Document => Print_Document,
      Config.Compare_Documents => Compare_Documents,
      Config.Play_Media => Play_Media, Config.Pause_Media => Pause_Media, Config.Stop_Media => Stop_Media,
      Config.Present => Present,
      Config.Measure => Measure,
      Config.Magnify => Magnify,
      Config.Read_Aloud => Read_Aloud, Config.Reflow_View => Reflow_View,
      Config.Copy_Region => Copy_Region,
      Config.Split_View => Split_View, Config.Draw_Ink => Draw_Ink, Config.Draw_Rectangle => Draw_Rectangle,
      Config.Draw_Ellipse => Draw_Ellipse, Config.Add_Text_Box => Add_Text_Box, Config.Draw_Line => Draw_Line,
      Config.Draw_Arrow => Draw_Arrow, Config.Draw_Highlighter => Draw_Highlighter,
      Config.Draw_Polygon => Draw_Polygon, Config.Add_Stamp => Add_Stamp,
      Config.Adjust_Drawings => Adjust_Drawings,
      Config.Pen_Color => Pen_Color, Config.Pen_Width => Pen_Width,
      Config.Undo_Mark => Undo_Mark, Config.Redo_Mark => Redo_Mark, Config.Edit_Annotation => Edit_Annotation,
      Config.Remove_Annotation => Remove_Annotation, Config.Restore_Annotation => Restore_Annotation,
      Config.New_Window => New_Window, Config.Move_To_Window => Move_To_Window,
      Config.Close_Window => Close_Window, Config.Move_Tab_Left => Move_Tab_Left,
      Config.Move_Tab_Right => Move_Tab_Right, Config.Recolour_Annotation => Recolour_Annotation,
      Config.Retarget_Link => Retarget_Link, Config.Reply_Comment => Reply_Comment,
      Config.Set_Review_Status => Set_Review_Status,
      Config.Set_Note_Icon => Set_Note_Icon,
      Config.Filter_Comments => Filter_Comments,
      Config.Sort_Comments => Sort_Comments,
      Config.Arrange_Pages => Arrange_Pages, Config.Merge_PDF => Merge_PDF, Config.Split_PDF => Split_PDF,
      Config.Insert_Blank_Page => Insert_Blank_Page, Config.Remove_Blank_Pages => Remove_Blank_Pages,
      Config.Save_In_Place => Save_In_Place, Config.Save_Pages_In_Place => Save_Pages_In_Place,
      Config.Crop_Pages => Crop_Pages, Config.Remove_Crops => Remove_Crops,
      Config.Add_Outline_Entry => Add_Outline_Entry, Config.Rename_Outline_Entry => Rename_Outline_Entry,
      Config.Remove_Outline_Entry => Remove_Outline_Entry, Config.Leave_Out_Page => Leave_Out_Page,
      Config.Point_Outline_Entry => Point_Outline_Entry, Config.Turn_Page_In_Copies => Turn_Page_In_Copies,
      Config.Redact_Areas => Redact_Areas, Config.Remove_Redactions => Remove_Redactions,
      Config.Save_Redacted => Save_Redacted, Config.Save_Smaller => Save_Smaller,
      Config.Save_Smaller_Lossless => Save_Smaller_Lossless, Config.Save_Flattened => Save_Flattened,
      Config.Save_Linearized => Save_Linearized, Config.Save_Archival => Save_Archival,
      Config.Save_Summary => Save_Summary, Config.Save_Summary_Pages => Save_Summary_Pages,
      Config.Check_Archival => Check_Archival, Config.Check_Accessibility => Check_Accessibility,
      Config.Save_Accessible => Save_Accessible, Config.Save_Properties => Save_Properties,
      Config.Pictures_To_PDF => Pictures_To_PDF,
      Config.Attach_File => Attach_File, Config.Set_Page_Labels => Set_Page_Labels, Config.Add_Link => Add_Link,
      Config.Add_Text_Field => Add_Text_Field, Config.Add_Check_Box => Add_Check_Box,
      Config.Add_Radio_Button => Add_Radio_Button, Config.Add_Drop_Down => Add_Drop_Down,
      Config.Add_Signature_Field => Add_Signature_Field,
      Config.Remove_Attachment => Remove_Attachment,
      Config.Search_Folder => Search_Folder,
      Config.Batch_Copies => Batch_Copies,
      Config.Sign_Copy => Sign_Copy,
      Config.Protect_Copy => Protect_Copy, Config.Unprotect_Copy => Unprotect_Copy,
      Config.Stamp_Footer => Stamp_Footer, Config.Stamp_Header => Stamp_Header,
      Config.Stamp_Watermark => Stamp_Watermark, Config.Stamp_Bates => Stamp_Bates,
      Config.Stamp_Picture => Stamp_Picture,
      Config.Sign_With_Picture => Sign_With_Picture, Config.Choose_Signature => Choose_Signature,
      Config.Draw_Signature => Draw_Signature, Config.Type_Signature => Type_Signature,
      Config.Export_Comments => Export_Comments, Config.Import_Comments => Import_Comments,
      Config.Switch_Pane => Switch_Pane];
   --  The fixed keys: with Ctrl, or Cmd on macOS, and alone.
   type Key_Binding is record
      Code : K.Key;
      Op : Command;
   end record;
   type Key_Map is array (Positive range <>) of Key_Binding;
   Primary_Keys : constant Key_Map :=
     [(K.D, Bookmark_Page), (K.H, Mark_Text), (K.B, Browse_Marks),
      (K.F, Find_Text), (K.C, Copy_Selection), (K.A, Select_Page), (K.G, Go_To), (K.I, Show_Info),
      (K.O, Choose), (K.Equal, Larger), (K.Numpad_Add, Larger), (K.Minus, Smaller),
      (K.Numpad_Substract, Smaller), (K.Z, Zoom_Percent), (K.J, Show_Results), (K.L, Toggle_Cover),
      (K.M, Measure), (K.K, Copy_Region), (K.U, Undo_Mark), (K.Y, Redo_Mark),
      (K.P, Print_Document), (K.Comma, Show_Settings), (K.E, Show_Overview)];
   Reader_Keys : constant Key_Map :=
     [(K.Page_Up, Previous_Page), (K.Page_Down, Next_Page), (K.Space, Next_Page), (K.F1, Menu),
      (K.M, Switch_Mode), (K.B, Toggle_Sidebar), (K.F7, Change_Theme), (K.F8, Change_Language),
      (K.F9, Shortcuts), (K.F11, Full_Screen), (K.F5, Present), (K.F2, Magnify),
      (K.F12, Read_Aloud), (K.F10, Split_View)];

   --  The command palette's shortcut column, as Files shows its own: what pressing runs the command, if anything.
   function Primary return String is (if Hostkit.Host.Current = Hostkit.Host.MacOS then "Cmd+" else "Ctrl+");
   --  A key's name as people know it: Page Up, F7, D, 0, or the sign it types.
   function Key_Name (Code : K.Key) return String is
      Raw : constant String := Code'Image;
      Name : String := (if Raw'Length > 4 and then Raw (Raw'First .. Raw'First + 3) = "KEY_"
                        then Raw (Raw'First + 4 .. Raw'Last) else Raw);
   begin
      for I in Name'First + 1 .. Name'Last loop
         Name (I) := (if Name (I) = '_' then ' '
                      elsif Name (I - 1) in '_' | ' ' then Name (I)
                      else Ada.Characters.Handling.To_Lower (Name (I)));
      end loop;
      return (case Code is when K.Equal => "=", when K.Minus => "-", when K.Comma => ",", when others => Name);
   end Key_Name;
   --  The keys the input code tests one by one, rather than through the tables above.
   type Chord is record
      Op : Command;
      Code : K.Key;
      Primary, Shift, Alt : Boolean := False;
   end record;
   Chords : constant array (Positive range <>) of Chord :=
     [(Next_Tab, K.Tab, True, False, False), (Previous_Tab, K.Tab, True, True, False),
      (Fit_Page, K.Key_0, True, False, False), (Actual_Size, K.Key_0, True, True, False),
      (Rotate_Right, K.R, True, False, False), (Rotate_Left, K.R, True, True, False),
      (Reflow_View, K.R, True, False, True),
      (Add_Note, K.N, True, False, False), (New_Window, K.N, True, True, False),
      (Close_Tab, K.W, True, False, False), (Close_Window, K.W, True, True, False),
      (Move_Tab_Left, K.Page_Up, True, True, False), (Move_Tab_Right, K.Page_Down, True, True, False),
      (Quit, K.Q, True, False, False), (Next_Match, K.F3, False, False, False),
      (Previous_Match, K.F3, False, True, False), (Go_Back, K.Left, False, False, True),
      (Go_Forward, K.Right, False, False, True), (Switch_Pane, K.F6, False, False, False),
      (Focus, K.F6, False, True, False)];
   function Shortcut_Text (C : Command; Bindings : Config.Shortcuts) return String is
   begin
      for B of Chords loop
         if B.Op = C then
            return (if B.Primary then Primary else "") & (if B.Shift then "Shift+" else "")
              & (if B.Alt then "Alt+" else "") & Key_Name (B.Code);
         end if;
      end loop;
      for B of Primary_Keys loop
         if B.Op = C then
            return Primary & Key_Name (B.Code);
         end if;
      end loop;
      for B of Reader_Keys loop
         if B.Op = C then
            return Key_Name (B.Code);
         end if;
      end loop;
      for Slot in Bindings'Range loop
         if Config."/=" (Bindings (Slot), Config.Unassigned) and then Bound (Bindings (Slot)) = C then
            return (if Slot > 9 then "Alt+" & Character'Val (55 + Slot) else Primary & Character'Val (48 + Slot));
         end if;
      end loop;
      return "";
   end Shortcut_Text;
   --  The catalog key of a command's name.
   function Command_Key (C : Command) return String is
     (if C = Quit then "quit_app" else Ada.Characters.Handling.To_Lower (C'Image));
   --  Highlight C in the palette's results, if it is among them.
   procedure Pick_Command (P : in out Guikit.Command_Palette.Palette; C : Command) is
      Shown : constant Guikit.Command_Palette.Command_Vectors.Vector := Guikit.Command_Palette.Results (P);
   begin
      for I in 1 .. Shown.Last_Index loop
         if Shown (I).Id = Command'Pos (C) + 1 then
            Guikit.Command_Palette.Move_Selection (P, I - Guikit.Command_Palette.Selected_Index (P));
            return;
         end if;
      end loop;
   end Pick_Command;

   --  The file chooser: a dialog centred over the window, as Files lists a folder in it. Inside, from the top: its
   --  title; Back, Forward and Up beside the path bar; the column headings; a row per entry; and the name field
   --  beside Cancel and Open. Offsets are from the dialog's top.
   type Box is record
      X, Y, Width, Height : Natural := 0;
   end record;
   function Chooser_Box (Width, Height : Natural) return Box is
      W : constant Natural := Natural'Min (Integer'Max (1, Width - 48), 880);
      H : constant Natural := Natural'Min (Integer'Max (1, Height - 48), 620);
   begin
      return (X => (Width - W) / 2, Y => (Height - H) / 2, Width => W, Height => H);
   end Chooser_Box;
   --  The search form, as Files' filter field: the field from Left, then a chip per option (literal, whole words,
   --  hidden text) ending at Right. Each chip is as wide as the widest of the labels A, B and C, so the chips keep
   --  their places whichever option is on. Index 0 is the field.
   Search_Top : constant := 100;
   Search_H : constant := 32;
   type Search_Boxes is array (0 .. 3) of Box;
   function Search_Layout (Left, Right : Natural; A, B, C : String) return Search_Boxes is
      Cell : constant Positive := Guikit.Layout.Caret_Advance_Width (22);
      Chip : constant Natural := 20 + Natural'Max (Guikit.Layout.Label_Pixel_Width (A, Cell),
                                                   Natural'Max (Guikit.Layout.Label_Pixel_Width (B, Cell),
                                                                Guikit.Layout.Label_Pixel_Width (C, Cell)));
      Field : constant Natural := Integer'Max (120, Right - Left - 3 * (Chip + 8));
      Result : Search_Boxes;
   begin
      Result (0) := (Left, Search_Top, Field, Search_H);
      for I in 1 .. 3 loop
         Result (I) := (Left + Field + 8 + (I - 1) * (Chip + 8), Search_Top, Chip, Search_H);
      end loop;
      return Result;
   end Search_Layout;
   --  The print dialog, as Files': a titled panel centred below Top, with the document's name, a row per setting (its
   --  label, its value and a step button each way), a line for the state, and Print and Cancel; the sheet preview
   --  at its right when the window has room. Label_W is the widest label's width in pixels, Print_W and Cancel_W
   --  the buttons'. Row 2, the page list, is a field without step buttons.
   Print_Line : constant := 22;
   type Catalog_Key is access constant String;
   Print_Keys : constant array (1 .. 10) of Catalog_Key :=
     [new String'("print_printer"), new String'("print_pages"), new String'("print_copies"),
      new String'("print_two_sided"), new String'("print_marks"), new String'("print_paper"),
      new String'("print_orientation"), new String'("print_scaling"), new String'("print_per_sheet"),
      new String'("print_booklet")];
   type Print_Row_Places is record
      Label, Value, Back, Forward : Box;
   end record;
   type Print_Row_Array is array (Print_Keys'Range) of Print_Row_Places;
   type Print_Places is record
      Panel, Title, Name, Status, Print, Cancel, Preview : Box;
      Close : Guikit.Layout.Close_Button_Layout;
      Rows : Print_Row_Array;
   end record;
   function Print_Layout (Width, Height, Top, Label_W, Print_W, Cancel_W : Natural) return Print_Places is
      Pad : constant := 12;
      Gap : constant := 6;
      Row_H : constant Natural := Guikit.Layout.Button_Height (Print_Line);
      Side_Pad : constant Natural :=
        Natural'Max (Guikit.Layout.Scaled (Guikit.Layout.Palette_Padding, Print_Line), Print_Line / 2);
      Rows_W : constant Natural :=
        Natural'Min (28 * Print_Line - 2 * Side_Pad, Integer'Max (0, Width - 88 - 2 * Side_Pad));
      Spare : constant Integer := Width - 88 - Rows_W - 2 * Side_Pad - Pad;
      Preview_W : constant Natural := (if Spare >= 240 then Natural'Min (360, Spare) else 0);
      Panel_W : constant Natural := Rows_W + 2 * Side_Pad + (if Preview_W > 0 then Pad + Preview_W else 0);
      Title_H : constant Natural := Print_Line + Pad;
      Room : constant Natural := Integer'Max (0, Height - Top - 32);
      Panel_H : constant Natural :=
        Natural'Min (Room, Title_H + 2 * (Print_Line + Pad) + Print_Keys'Length * (Row_H + Gap) + Row_H + Pad);
      X : constant Natural := Integer'Max (0, Width - Panel_W) / 2;
      Y : constant Natural := Top + (Room - Panel_H) / 2;
      Bottom : constant Natural := Y + Panel_H;
      Left : constant Natural := X + Side_Pad;
      Names_W : constant Natural := Natural'Min (Rows_W / 2, Label_W);
      Button_W : constant Natural := Natural'Min (Row_H, (Rows_W - Names_W) / 4);
      Value_X : constant Natural := Left + Names_W + Natural'Min (Pad, (Rows_W - Names_W) / 4);
      Up_X : constant Natural := Left + Rows_W - Button_W;
      Down_X : constant Natural := Up_X - Button_W;
      Next_Y : Natural := Y + Title_H;
      --  What of Wanted fits above the panel's bottom.
      function Fitting (At_Y, Wanted : Natural) return Natural is (if At_Y + Wanted <= Bottom then Wanted else 0);
      Result : Print_Places;
   begin
      Result.Panel := (X, Y, Panel_W, Panel_H);
      Result.Title :=
        (Left, Y + Guikit.Layout.Panel_Edge_Inset (Print_Line),
         Integer'Max (0, Panel_W - Side_Pad - Guikit.Layout.Close_Button_Reserve (Print_Line)), Print_Line);
      Result.Close := Guikit.Layout.Panel_Close_Button (X, Y, Panel_W, Panel_H, Print_Line);
      Result.Name := (Left, Next_Y, Rows_W, Fitting (Next_Y, Print_Line));
      Next_Y := Next_Y + Print_Line + Pad;
      for I in Print_Keys'Range loop
         Result.Rows (I) :=
           (Label => (Left, Next_Y, Names_W, Fitting (Next_Y, Row_H)),
            Value => (Value_X, Next_Y, (if I = 2 then Left + Rows_W else Down_X) - Value_X, Fitting (Next_Y, Row_H)),
            Back => (if I = 2 then (others => <>) else (Down_X, Next_Y, Button_W, Fitting (Next_Y, Row_H))),
            Forward => (if I = 2 then (others => <>) else (Up_X, Next_Y, Button_W, Fitting (Next_Y, Row_H))));
         Next_Y := Next_Y + Row_H + (if I = Print_Keys'Last then Pad else Gap);
      end loop;
      Result.Status := (Left, Next_Y, Rows_W, Fitting (Next_Y, Print_Line));
      Next_Y := Next_Y + Print_Line + Pad;
      Result.Cancel := (Left + Rows_W - Natural'Min (Rows_W / 2, Cancel_W), Next_Y, Natural'Min (Rows_W / 2, Cancel_W),
                        Fitting (Next_Y, Row_H));
      Result.Print := (Integer'Max (Left, Result.Cancel.X - Pad - Print_W), Next_Y,
                       Natural'Min (Print_W, Result.Cancel.X - Left), Fitting (Next_Y, Row_H));
      if Preview_W > 0 then
         Result.Preview := (Left + Rows_W + Pad, Y + Title_H, Preview_W,
                            Integer'Max (0, Bottom - Pad - Print_Line - Pad - (Y + Title_H)));
      end if;
      return Result;
   end Print_Layout;
   --  A label without the colon and blanks some languages end it with, as Files labels its rows.
   function Bare (Label : String) return String is
     (if Label'Length > 0 and then Label (Label'Last) in ':' | ' ' then Bare (Label (Label'First .. Label'Last - 1))
      else Label);
   Chooser_Nav_Y : constant := 42;
   Chooser_Bar_H : constant := 30;
   Chooser_Head_Y : constant := 82;
   Chooser_Head_H : constant := 28;
   Chooser_Rows_Y : constant := 112;
   Chooser_Foot_H : constant := 56;
   Chooser_Line : constant := 22;
   --  What each part of the chooser does, kept beside the node a screen reader hears of it.
   type Chooser_Part is
     (Panel_Part, Crumb_Part, Back_Part, Forward_Part, Up_Part, Name_Head, Modified_Head, Size_Head, Name_Field,
      Cancel_Part, Open_Part, Entry_Part);
   package Part_Vectors is new Ada.Containers.Vectors (Positive, Chooser_Part);
   function Chooser_Step return Positive is (Guikit.Item_Grid.Row_Step (Guikit.Item_Grid.Details, 1_000, Chooser_Line));
   function Chooser_Rows (Width, Height : Natural) return Positive is
     (Integer'Max (1, (Chooser_Box (Width, Height).Height - Chooser_Rows_Y - Chooser_Foot_H) / Chooser_Step));

   --  The system's faces for what the interface's face lacks, such as Urdu's heh goal and yeh barree.
   function Fallback_Faces return Guikit.Text.Font_Path_Vectors.Vector is
     (Guikit.Fonts.Fallback_Font_Paths (Viewer_Window.Interface_Font));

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
