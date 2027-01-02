with Viewer_Accessibility;
with Viewer_Picture_PDFs;
with Pdflib.Annotation_Copies;
with Pdflib.Picture_Documents;
with Pdflib.Accessibility;
with Viewer_Batch;
with Viewer_Folder_Search;
with Pdflib.Archival_Copies;
with Hostkit;
with Viewer_Printing;
separate (Viewer_Desktop)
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
      return Boolean
is
   Finder_Test : constant Boolean := Smoke and then not Headless and then Hostkit.Host.Current = Hostkit.Host.MacOS;
   App : Controller;
   Pictures : Viewer_Images.Cache;
   Font : Guikit.Text.Renderer;
   --  Up to Max_Windows windows, each with its own native window, renderer and
   --  tabs. The code works on the current window, This: its own parts are
   --  reached through Win, Native, Device and Tabs, and the rest of its state
   --  is held in the variables below while it is current (Switch_To).
   Max_Windows : constant := 4;
   type Device_Access is access GPU.Vulkan_Renderer;
   type Views_Access is access Views;
   --  One window's own parts.
   --  @field Shell Its native window and input queue.
   --  @field Screen Its renderer.
   --  @field Pages Its tabs.
   --  @field Live The window is open.
   --  @field Doomed The window is to be closed once the current pass is over.
   --  @field Watching Its drop watch is installed.
   --  @field Made Its native window or headless renderer was made.
   --  @field Settings_Only It shows the settings and nothing else, as Files' settings window does.
   type Window_Shell is record
      Shell : Window_Access;
      Screen : Device_Access;
      Pages : Views_Access;
      Live, Doomed, Watching, Made, Settings_Only : Boolean := False;
   end record;
   Shells : array (1 .. Max_Windows) of Window_Shell :=
     [1 => (Shell => new Window, Screen => new GPU.Vulkan_Renderer, Pages => new Views, Live => True,
            others => <>),
      others => <>];
   This : Positive := 1;
   --  The window that last had the keyboard: opens from the system go there.
   Focus_Window : Positive := 1;
   function Win return not null Window_Access is (Shells (This).Shell);
   function Native return W.Window_Reference is (W.Window (Shells (This).Shell.all)'Unchecked_Access);
   function Device return not null Device_Access is (Shells (This).Screen);
   function Tabs return not null Views_Access is (Shells (This).Pages);
   function Window_Key (I : Positive) return Guikit.Accessibility.Window_Id is (Guikit.Accessibility.Window_Id (I));
   Started, Presented, Verified, Done : Boolean := False;
   Width : Positive := 1024;
   Height : Positive := 768;
   --  The window's size in screen coordinates, as W.Init takes it and the
   --  settings keep it. Width and Height are the framebuffer's pixels.
   Window_Width : Positive := 1024;
   Window_Height : Positive := 768;
   Scale : Density := 1.0;
   Current : Positive := 1;
   function First_Tab return Positive is
      Start : Positive := Current;
      Remaining : Natural := Integer'Max (0, Width / Tab_Span - 1);
   begin
      while Start > Tabs.all'First and then Remaining > 0 loop
         Start := Start - 1;
         if Tabs (Start).Id /= 0 then
            Remaining := Remaining - 1;
         end if;
      end loop;
      return Start;
   end First_Tab;
   type Request_Kind is (Startup, Preferences, Restore, Commit, Erase, Write_JSON, Write_MD, Write_PDF,
                         Write_PNG, Write_All_PNG, Write_Text, Write_Copy, Write_Attachment,
                         Write_Pages, Write_In_Place, Write_Pages_In_Place,
                         Write_Redacted, Write_Smaller, Write_Flattened, Write_Linearized, Write_Summary,
                         Write_Archival,
                         Write_Signed,
                         Write_Protected, Write_Unprotected,
                         Write_Stamped, Write_Comments, Read_Comments, Add_Trust, Remove_Trust,
                         Clear_Trust, List_Printers, Print_Job, Compare_Job, Media_Job, Archival_Job,
                         Accessibility_Job, Figures_Job, Write_Accessible,
                         Folder_Search_Job, Batch_Job, Pictures_Job);
   type Transfer is record
      Kind : Request_Kind := Startup;
      Slot : Natural := 0;
      Page : Positive := 1;
      --  The resolution of page images.
      DPI : Positive range 36 .. 1200 := 150;
      --  The layers switched in the tab, which printing and page and text exports follow.
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector;
      --  The chosen pages of a new PDF of pages, and the other document of a merge with its page list.
      Choices : Pdflib.Page_Copies.Choice_Vectors.Vector;
      --  The parts of a split, each written to its own new PDF in place of Choices.
      Parts : Viewer_Page_Copies.Part_Vectors.Vector;
      Other, List : Unbounded_String;
      --  The tab's crop boxes and edited outline for a new PDF of pages.
      Crops, Other_Crops : Pdflib.Page_Copies.Choice_Vectors.Vector;
      --  The areas of a redacted copy.
      Areas : Pdflib.Page_Copies.Redactions.Area_Vectors.Vector;
      --  The text a stamped copy puts on its pages.
      Stamp : Pdflib.Page_Copies.Stamping;
      --  Marks read from a comments file, and how many of its annotations became none.
      Imported : Local.Marks.Vector;
      Skipped : Natural := 0;
      --  Whether a smaller copy keeps every pixel of its pictures.
      Keep_Images : Boolean := False;
      --  The pixels per inch and JPEG quality a smaller copy scales pictures down to.
      Shrink : Positive range 36 .. 2_400 := 150;
      Quality : Positive range 1 .. 100 := 75;
      --  The texts a comment summary is written in, and whether its pages come with it.
      Names : Viewer_Comment_Summary.Words;
      With_Pages : Boolean := False;
      Outline : Viewer_Outline_Edits.Item_Vectors.Vector;
      Outline_Edited : Boolean := False;
      Anchors : Viewer_Signatures.Anchor_Lists.Vector;
      Data : Local.Snapshot;
      Config : Viewer_Settings.Config;
      Result : Local.Outcome := Local.Missing;
      Source, Target, Extension : Unbounded_String;
      Replace, Permitted, Locked : Boolean := False;
      --  The window that asked for a user's write, which hears how it went.
      Origin : Natural := 0;
      --  The printers found, the default in Other; and what to print.
      Printers : Hostkit.String_Vectors.Vector;
      Job : Viewer_Printing.Options;
      --  A comparison's changes, and whether it read everything.
      Changes : Viewer_Compare.Change_Vectors.Vector;
      Complete : Boolean := True;
      --  A sound or video to play, and what it was made into; the player takes Media.
      Clip : Viewer_Media.Summary;
      Media : Viewer_Media.Prepared;
      --  What a PDF/A check or copy found, and the level it was for.
      Archive : Pdflib.Archival_Copies.Report;
      Part : Pdflib.Archival_Copies.Level := Pdflib.Archival_Copies.A_2B;
      --  What an accessibility check found.
      Access_Found : Pdflib.Accessibility.Report;
      --  The pictures and formulas without alternative text, and the title, read for an accessible copy; and the
      --  fixes the copy gets.
      Figures_Found : Pdflib.Accessibility.Figure_Vectors.Vector;
      Old : Viewer_Accessibility.Properties;
      --  The command a Figures_Job or Write_Accessible serves: an accessible copy, a copy with properties, an
      --  attached file, page labels or a link; and for an attached file, the file, read on the writer task.
      Fix_Intent : Command := Save_Accessible;
      Attach_Path : Unbounded_String;
      Fixes : Pdflib.Annotation_Copies.Document_Fixes;
      --  A folder search's text, in Target, with the folder in Other; what it found, what it covered, and how it ended.
      Hits : Viewer_Folder_Search.Hit_Vectors.Vector;
      Covered : Viewer_Folder_Search.Summary;
      Searched : Viewer_Folder_Search.Outcome := Viewer_Folder_Search.Done;
      --  A batch: the folder in Other, the target folder in Target; the copy made, what was done and how it ended.
      Batch_Kind : Viewer_Batch.Action := Viewer_Batch.PDF_A;
      Batch_Done : Viewer_Batch.Summary;
      Batched : Viewer_Batch.Outcome := Viewer_Batch.Done;
      Paper : Pdflib.Picture_Documents.Paper := Pdflib.Picture_Documents.A4;
      Pictured : Viewer_Picture_PDFs.Outcome := Viewer_Picture_PDFs.Written;
      Picture_Count : Natural := 0;
      Failed_Name : Unbounded_String;
   end record;
   --  Write a user-selected file on the writer task.
   --  @param Store Private directory to protect.
   --  @param Item The request, one of the Write kinds.
   --  @return Its outcome.
   function Export_File (Store : Viewer_Files.Owner; Item : Transfer) return Local.Outcome is separate;
   --  The texts a comment summary is written in, from the catalog.
   function Summary_Words return Viewer_Comment_Summary.Words is separate;
   --  The words naming a mark in the interface language, for the marks list's filter: its kind, or Status and its
   --  status, and a note's icon.
   function Mark_Words (Item : Local.Mark) return String is separate;
   --  Open the private store and read the preferences and trusted certificates.
   --  @param Store The writer's store.
   --  @param Request Receives the preferences, lock, certificates and outcome.
   --  @param Writable Whether the store's lock was taken.
   procedure Start_Store (Store : in out Viewer_Files.Owner; Request : in out Transfer; Writable : out Boolean) is
      Config : Viewer_Settings.Config;
   begin
      Writable := Viewer_Files.Acquire
        (Store, (if State_Directory /= "" then State_Directory else Viewer_Files.Directory));
      Request.Result := (if not Viewer_Settings.Load (Store, Config) then Local.Damaged
                         elsif Writable then Local.Ready else Local.Read_Only);
      Request.Config := Config;
      Request.Locked := Writable;
      Request.Anchors := Viewer_Trust.Load (Store);
   end Start_Store;
   task Writer is
      pragma Storage_Size (16 * 1024 * 1024);
      entry Start_Work (Item : Transfer);
      entry Finish (Item : out Transfer);
   end Writer;
   --  On the writer task: find the printers, print, or compare with another version, for Request.
   procedure Print_Work (Request : in out Transfer) is separate;
   task body Writer is separate;
   type Record_State is record
      Data : Local.Snapshot;
      Loaded, Blocked, Saving, Removed : Boolean := False;
      Due : Time := Time_First;
   end record;
   States : array (1 .. 32) of Record_State;
   Settings : Viewer_Settings.Config;
   --  The certificates the user trusts, in DER.
   Anchors : Viewer_Signatures.Anchor_Lists.Vector;
   Tree : Accessibility_Node_Vectors.Vector;
   type Binding_Kind is
     (Passive, Invoke, Switch_Tab, Open_Link, Pick, Read_Document, Fill_Widget, Pick_File, Pick_Media, Pick_Layout);
   type Binding is record
      Kind : Binding_Kind := Passive;
      Index : Natural := 0;
   end record;
   type Binding_Array is array (1 .. 512) of Binding;
   Actions : Binding_Array;
   Access_Focus : Natural := 0;
   Published_Tab : Session_Id := 0;
   Attached, Bridge_Failed, RTL : Boolean := False;
   --  The language the interface speaks, as a two-letter code; an accessible copy proposes it.
   Interface_Language : Unbounded_String := To_Unbounded_String ("en");
   --  The sound or video playing, from which document and where on its page.
   Player : Viewer_Players.Player;
   use type Viewer_Players.Phase;
   Play_Slot : Natural := 0;
   Play_Source : Unbounded_String;
   Play_Item : Viewer_Media.Summary;
   Play_Seen : Natural := 0;
   Edit_Keys : Viewer_Settings.Shortcuts;
   --  Every language's default stamp text, named Approved in copies; then the locale Code again.
   procedure Name_Stamps (Code : String) is separate;
   procedure Language is
      --  Each language's catalogue code; Automatic has none and follows the host.
      Codes : constant array (Config.Language) of String (1 .. 2) :=
        [Config.Automatic => "  ", Config.English => "en", Config.Danish => "da", Config.German => "de",
         Config.French => "fr", Config.Spanish => "es", Config.Swedish => "sv", Config.Norwegian => "nb",
         Config.Dutch => "nl", Config.Italian => "it", Config.Portuguese => "pt", Config.Finnish => "fi",
         Config.Hebrew => "he", Config.Persian => "fa", Config.Urdu => "ur", Config.Yiddish => "yi",
         Config.Arabic => "ar"];
      Code : constant String := (if Settings.Locale = Config.Automatic then "" else Codes (Settings.Locale));
      Locale : constant String :=
        (if Code = "" then Messages.Program_Locale.Detected (Hostkit.Host.Native_Locale) else Code);
   begin
      RTL := Locale'Length >= 2 and then Locale (Locale'First .. Locale'First + 1) in "ar" | "he" | "fa" | "ur" | "yi";
      if Locale'Length >= 2
        and then Viewer_Accessibility.Valid_Language (Locale (Locale'First .. Locale'First + 1))
      then
         Interface_Language := To_Unbounded_String (Locale (Locale'First .. Locale'First + 1));
      end if;
      if Set_Locale /= null then
         Name_Stamps (Code);
      end if;
   end Language;
   Persistent : constant Boolean := State_Directory /= "" or else (not Headless and then not Smoke);
   Writer_Busy, Can_Write, Settings_Dirty : Boolean := False;
   type Dialog_Kind is (Reading_Page, Mark_List, Edit_Note, Recent_List, Trust_List, Confirm_Action, Export_Path,
                        Confirm_Overwrite, Save_Error, Bind_Keys, Fill_Text, Fill_Choice, Pick_Input, Save_Password,
                        Print_Setup, Settings_Pane, Page_Grid, New_Password, Folder_Hits, Batch_Choice);
   --  In the dialog for a protected copy's passwords, whether the permissions password is asked for, and
   --  whether the opening password was left empty.
   Owner_Step, Opening_Blank : Boolean := False;
   --  The print dialog: the printers found, what is chosen, and the row the keys change.
   Printer_Names : Hostkit.String_Vectors.Vector;
   Print_Choice : Viewer_Printing.Options;
   Print_Row : Positive := 1;
   --  The settings panel, as Files has it, and what screen readers are told of it.
   Settings_Form : Guikit.Settings_Panel.Panel;
   --  Where the last frame drew the settings panel or command palette, for clicks, and what screen readers hear.
   Pane_X, Pane_Y, Pane_Width, Pane_Height : Natural := 0;
   Pane_Nodes : Accessibility_Node_Vectors.Vector;
   Chooser_Parts : Part_Vectors.Vector;
   --  The sheet side the print dialog's preview shows.
   Print_Sheet : Positive := 1;
   --  The widget whose field the fill dialog changes.
   Filling : Viewer_Details.Row;
   Dialog, Interrupted : Dialog_Kind := Reading_Page;
   Intent : Command := Bookmark_Page;
   Mark_Index : Positive := 1;
   --  The marks list's find field takes typing; the text to find is Field.
   Finding : Boolean := False;
   --  The order of the marks list, moved on with S.
   Marks_Order : Local.Mark_Order := Local.As_Kept;
   --  The drawing tool and what it is drawing.
   --  The pages, or the other document of a merge and its page list, that the path dialog of a new PDF of pages
   --  goes on to save; Pending_Other is set while the page list of a merge is asked for.
   Pending_Pages : Pdflib.Page_Copies.Choice_Vectors.Vector;
   Pending_Parts : Viewer_Page_Copies.Part_Vectors.Vector;
   Pending_Other, Pending_List : Unbounded_String;
   Pen : Viewer_Drawings.Draft;
   --  An accessible copy: the pictures and formulas to describe, the answer asked for (0 the language, 1 the
   --  title, then each picture, then the new file), the title the document had, and the fixes so far.
   Accessible_Figures : Pdflib.Accessibility.Figure_Vectors.Vector;
   Accessible_Step : Natural := 0;
   Accessible_Old : Viewer_Accessibility.Properties;
   Accessible_Fixes : Pdflib.Annotation_Copies.Document_Fixes;
   --  Whether a batch asks for its watermark's text, or for its copies' passwords, once its kind is chosen.
   Batch_Stamping, Batch_Protecting : Boolean := False;
   --  Whether an accessible copy is asking for a picture's alternative text rather than the new file.
   function Describing return Boolean is
     (Accessible_Step in 2 .. Natural (Accessible_Figures.Length) + 1);
   --  The catalog key that names the text field of a note or path dialog.
   function Field_Hint return String is
     (if Dialog = Edit_Note then
        (if Intent = Edit_Annotation then "annotation_text" elsif Intent = Reply_Comment then "reply_text"
         elsif Intent in Add_Outline_Entry | Rename_Outline_Entry then "outline_title" elsif not Pen.Boxing then "note"
         elsif Pen.Tool = Local.Stamp then "stamp_text" else "text_box")
      elsif Dialog = Fill_Text then "fill_text"
      elsif Dialog = Pick_Input then
        (if Intent = Pictures_To_PDF then
           (if Length (Pending_Other) = 0 then "pictures_hint" else "pictures_target_hint")
         elsif Intent = Batch_Copies then
           (if Batch_Stamping then "batch_watermark_hint" elsif Length (Pending_Other) = 0 then "batch_hint"
            else "batch_target_hint")
         elsif Intent = Search_Folder then
           (if Length (Pending_Other) = 0 then "folder_search_hint" else "folder_search_text_hint")
         elsif Intent = Arrange_Pages then "pages_hint" elsif Intent = Split_PDF then "split_hint"
         elsif Intent = Compare_Documents then "compare_hint" elsif Length (Pending_Other) > 0 then "merge_pages_hint"
         else "merge_hint")
      elsif Intent = Attach_File then
        (case Accessible_Step is when 0 => "attach_hint", when 1 => "attach_description_hint",
            when others => "properties_target_hint")
      elsif Intent = Set_Page_Labels then
        (if Accessible_Step = 0 then "labels_hint" else "properties_target_hint")
      elsif Intent = Remove_Attachment then "properties_target_hint"
      elsif Intent = Retarget_Link then "link_hint"
      elsif Intent in Sign_With_Picture | Choose_Signature then "signature_path_hint"
      elsif Intent = Type_Signature then "signature_name_hint"
      elsif Intent = Add_Radio_Button then
        (case Accessible_Step is when 0 => "radio_name_hint", when 1 => "radio_choice_hint",
            when others => "radio_target_hint")
      elsif Intent = Add_Drop_Down then
        (case Accessible_Step is when 0 => "field_name_hint", when 1 => "options_hint",
            when others => "properties_target_hint")
      elsif Intent in Add_Text_Field | Add_Check_Box | Add_Signature_Field then
        (if Accessible_Step = 0 then "field_name_hint" else "properties_target_hint")
      elsif Intent = Add_Link then
        (if Accessible_Step = 0 then "link_hint" else "properties_target_hint")
      elsif Intent = Save_Properties then
        (case Accessible_Step is when 0 => "accessible_title_hint", when 1 => "properties_author_hint",
            when 2 => "properties_subject_hint", when 3 => "properties_keywords_hint",
            when others => "properties_target_hint")
      elsif Intent = Save_Accessible then
        (case Accessible_Step is when 0 => "accessible_language_hint", when 1 => "accessible_title_hint",
            when others => (if Describing then "accessible_picture_hint" else "accessible_target_hint"))
      elsif Intent = Trust_Certificate then "trust_hint"
      elsif Intent = Save_Attachment then "attachment_hint" elsif Intent = Save_Redacted then "redacted_hint"
      elsif Intent in Save_Smaller | Save_Smaller_Lossless then "smaller_hint"
      elsif Intent = Save_Flattened then "flattened_hint"
      elsif Intent = Save_Linearized then "linearized_hint"
      elsif Intent in Save_Summary | Save_Summary_Pages then "summary_hint"
      elsif Intent = Filter_Comments then "filter_comments_hint"
      elsif Intent = Save_Archival then "archival_hint"
      elsif Intent = Sign_Copy then (if Length (Pending_Other) = 0 then "sign_key_hint" else "sign_target_hint")
      elsif Intent = Protect_Copy then "protect_hint" elsif Intent = Unprotect_Copy then "unprotect_hint"
      elsif Intent in Stamp_Footer .. Stamp_Picture then
        (if Length (Pending_Other) > 0 then "stamp_target_hint"
         else Ada.Characters.Handling.To_Lower (Intent'Image) & "_hint")
      elsif Intent = Export_Comments then "export_comments_hint"
      elsif Intent = Import_Comments then "import_comments_hint"
      elsif Intent = Export_All_Pages then "export_all_pages_hint" elsif Intent = Export_Text then "export_text_hint"
      elsif Intent = Export_Page then "export_page_hint"
      else "export_hint");
   --  What follows the field's name: for a picture of an accessible copy, which of them it is and its page; for a
   --  picture to place, its opacity, its size, its lower left corner and the keys that change them.
   function Field_Note return String;
   --  The extension of the attachment the path dialog saves.
   Saved_Extension : Unbounded_String;
   function Color_Name (Index : Viewer_Highlights.Ink) return String is
     (Text (case Index is when 0 => "mark_amber", when 1 => "mark_green", when 2 => "mark_blue",
               when 3 => "mark_pink", when 4 => "mark_red", when 5 => "mark_black"));
   Editing : Natural := 0;
   Message : Unbounded_String;
   Private_Clipboard : Unbounded_String;
   Caret, Origin : Natural := 0;
   Field : Wide.Unbounded_Wide_Wide_String;
   Pending_Write : Transfer;
   --  Whether the password dialog asks for the document's own password while signing an encrypted document,
   --  which comes before the key bundle's.
   function Asks_Document_Password return Boolean is
     (Pending_Write.Kind = Write_Signed and then Pending_Write.Data.Encrypted
      and then not Viewer_Copies.Document_Key.Is_Held);
   --  The sources the user has agreed, this session, to have the marks written into.
   Agreed_Sources : Viewer_Chooser.Paths.Vector;
   Pending_Recent : Unbounded_String;
   --  What the last folder search found; the results dialog lists Folder_Found.
   Folder_Found : Viewer_Folder_Search.Hit_Vectors.Vector;
   --  A batch's target folder, while the kind of copy is chosen; its folder is in Pending_Other.
   Batch_Target : Unbounded_String;
   Failed_Slot : Natural := 0;
   Preferences_Paused : Boolean := False;
   Queued, Writing_Action, Closing, Exiting, Discarding : Boolean := False;
   function Dirty (S : Record_State) return Boolean is (S.Data.Revision > S.Data.Saved);
   function Has_State return Boolean is
     (Tabs (Current).Slot > 0 and then States (Tabs (Current).Slot).Loaded
      and then not States (Tabs (Current).Slot).Blocked and then not States (Tabs (Current).Slot).Removed);
   function Can_Edit return Boolean is (Can_Write and then Has_State);
   --  Play the current tab's Number-th sound or video: made ready on the writer task, then played.
   procedure Play_Clip (Number : Positive) is separate;
   --  Play, pause or stop sound and video.
   procedure Media_Command (Op : Command) is separate;
   --  Play the current tab's Number-th sound or video, or pause or resume it while it plays.
   procedure Press_Media (Number : Positive) is separate;
   Known : Descriptions;
   Next : Positive := 1;
   Controls : Buttons;
   Count : Natural := 0;
   Entry_Text : Secret;
   Sidebar, Focused, Choosing, Browsing : Boolean := False;
   --  A presentation shows one fitted page at a time without controls.
   --  Presented_From is the view to return to; Advancing turns pages every
   --  Settings.Advance_Seconds, next at Next_Advance.
   Presenting, Presented_Full_Screen, Advancing : Boolean := False;
   Presented_Layout : Mode := Single;
   Presented_Sizing : Fit_Mode := Whole;
   Presented_Factor : Zoom := 1.0;
   Next_Advance : Time := Time_First;
   --  Measuring takes two clicks on the current page: Measure_Points of
   --  them so far, at Measure_From and Measure_To on Measure_Page.
   Measuring : Boolean := False;
   Measure_Points, Measure_Page : Natural := 0;
   Measure_From, Measure_To : Geometry.Point := (0.0, 0.0);
   --  Cropping takes two clicks too: Crop_Points of them so far, the first at Crop_From on Crop_Page.
   --  Marking areas for redaction takes the same two clicks, and so does the box of a picture to place, which
   --  Placing ends with Place_Box on Place_Page, canonical, for the dialogs that follow.
   --  Linking takes them as well, for the area of a link, which then goes on as Add_Link does with selected text,
   --  or of a new form field, as Area_For says.
   Cropping, Redacting, Placing, Linking : Boolean := False;
   --  What the area Linking picks is for.
   type Area_Use is (For_Link, For_Text_Field, For_Check_Box, For_Radio_Button, For_Drop_Down, For_Signature_Field);
   --  The command that picks areas for each use, and the use of each such command.
   Area_Command : constant array (Area_Use) of Command :=
     [For_Link => Add_Link, For_Text_Field => Add_Text_Field, For_Check_Box => Add_Check_Box,
      For_Radio_Button => Add_Radio_Button, For_Drop_Down => Add_Drop_Down, For_Signature_Field => Add_Signature_Field];
   function Area_Of (Op : Command) return Area_Use is
     (case Op is when Add_Check_Box => For_Check_Box, when Add_Radio_Button => For_Radio_Button,
         when Add_Drop_Down => For_Drop_Down, when Add_Signature_Field => For_Signature_Field,
         when Add_Link => For_Link, when others => For_Text_Field);
   --  Whether the next radio button joins the group Accessible_Fixes holds, rather than starting one.
   Adding_Button : Boolean := False;
   Area_For : Area_Use := For_Link;
   Crop_Points, Crop_Page : Natural := 0;
   Crop_From : Geometry.Point := (0.0, 0.0);
   Place_Page : Positive := 1;
   Place_Every : Boolean := False;
   Place_Box : Geometry.Rectangle := ((0.0, 0.0), (0.0, 0.0));
   --  How opaque the placed picture is, in percent; Alt and Page Up or Page Down change it while it is shown.
   Place_Opacity : Viewer_Picture_Preview.Percent := 100;
   --  Signing puts the signature picture where the page is clicked next, as a picture mark (Sign_At). The
   --  signature decoder holds, or is decoding, the picture at Signature_Decoded, which follows the setting.
   Signing : Boolean := False;
   Signature_Decoded : Unbounded_String;
   --  The box a placed signature picture is fitted into, in points: about 5 by 2.5 centimetres.
   Signature_Width : constant := 150.0;
   Signature_Height : constant := 75.0;
   --  While a signature is drawn (Draw_Signature), the ink pen is on and Enter keeps the ink marks drawn since
   --  it started, those not among Sketch_Before, as the new signature picture (Finish_Sketch).
   Sketching : Boolean := False;
   Sketch_Before : Local.Marks.Vector;
   --  The folder signature pictures made in the viewer are kept in, beside the preferences.
   function Signature_Folder return String is
     ((if State_Directory /= "" then State_Directory else Viewer_Files.Directory) & "/signatures");
   --  While the new PDF of a picture is asked for, its picture is shown in its box (Viewer_Picture_Preview).
   function Previewing_Picture return Boolean is
     (Dialog = Export_Path and then Intent = Stamp_Picture and then Length (Pending_Other) > 0);
   --  A forward search still to show in the first tab: its source file and
   --  line, with Line = 0 once it is done.
   Forward_File : Unbounded_String;
   Forward_Line : Natural := 0;
   --  Reading aloud speaks each page once its text is in, Spoken_Sent
   --  being the page last spoken.
   Reading_Aloud : Boolean := False;
   --  Copying a region takes two clicks: Snap_Points of them so far, the
   --  first at Snap_X, Snap_Y. With two, the next frame copies Snap_Region.
   Snapping : Boolean := False;
   Snap_Points : Natural := 0;
   Snap_X, Snap_Y : Integer := 0;
   Snap_Region : Image_Rectangle;
   --  A split view shows Left_Tab and Right_Tab side by side, the current
   --  tab being one of them; Split_Column is where the right pane begins.
   Split : Boolean := False;
   Left_Tab, Right_Tab : Positive := 1;
   Split_Column : Natural := 0;
   Spoken_Sent : Natural := 0;
   Palette, Entering, Zooming, Information : Boolean := False;
   --  The information pane's first line shown, and its width beside the document while it is open, as Files' own.
   Info_Scroll : Natural := 0;
   function Print_Places_Now return Print_Places is separate;
   function Info_Room return Natural is
     (if Information and then not Focused and then Dialog = Reading_Page then Info_Pane_Width (Width) else 0);
   Searching, Drag_Text : Boolean := False;
   Draft : VT.Request;
   Drag_Start : VT.Caret;
   type Visible_Page is record
      Id : Session_Id;
      Page : Positive;
      Mapping : Placement;
   end record;
   type Visible_Pages is array (1 .. 41) of Visible_Page;
   Visible : Visible_Pages;
   Visible_Count : Natural := 0;
   --  A page drawn this frame that the lens may show sharply.
   --  @field Version The tab's session generation.
   --  @field Page Physical page.
   --  @field Shown The page at its shown size, in framebuffer pixels.
   --  @field Factor The zoom it is shown at.
   --  @field Turn Its extra rotation.
   type Lens_Page is record
      Version : Stamp;
      Page : Positive := 1;
      Shown : Image_Rectangle;
      Factor : Zoom := 1.0;
      Turn : Rotation := 0;
   end record;
   type Lens_Array is array (1 .. 4) of Lens_Page;
   Lens_Pages : Lens_Array;
   Lens_Count : Natural := 0;
   --  The command palette, as Files has it: its query, results and selection, and the commands last given it.
   Command_List : Guikit.Command_Palette.Palette;
   Command_Rows : Guikit.Command_Palette.Command_Vectors.Vector;
   Panel_Mode : Section := Thumbnails;
   function Section_Key return String is
     (case Panel_Mode is
         when Thumbnails => "thumbnails", when Details => "details", when Contents => "outline",
         when Annotations => "show_annotations", when Marks => "browse_marks", when Results => "show_results",
         when Changes => "compare_changes");
   function Paired (Page : Positive) return Boolean is (Page > 1 or else not Settings.Separate_Cover);
   function Spread_Start (Page : Positive) return Positive is
     (if not Paired (Page) then 1 elsif Settings.Separate_Cover then Page - Page mod 2
      else Page - (Page - 1) mod 2);
   procedure Edit (Value : in out Wide.Unbounded_Wide_Wide_String; E : Event; Max : Positive;
                   Numeric : Boolean := False) is separate;
   --  A text field's value as shown in Pixels: the end near the caret, the caret as | and a selection in [ ].
   function Display_Field (Value : Wide.Unbounded_Wide_Wide_String; Pixels : Natural) return String is separate;
   Address : Unbounded_String;
   Address_Shown : Boolean := False;
   function Columns return Positive is (Integer'Max (1, (Width - 80) / 20));
   function Address_Lines return Natural is ((Length (Address) + Columns - 1) / Columns);
   function Can_Launch return Boolean is
     (not Headless and then Hostkit.Host.Current /= Hostkit.Host.Unsupported and then Height >= 270
      and then (Hostkit.Host.Current /= Hostkit.Host.Windows or else Length (Address) <= 259)
      and then Width >= 320 and then 240 + 26 * Address_Lines <= Height);
   --  A page's thumbnail: its pixels, the edge it was made for, and the edge last asked for, or 0 once it came.
   type Thumb is record
      Version : Stamp;
      Page : Natural := 0;
      Width, Height, Edge, Want : Natural := 0;
      Bytes : Guikit.Shared_Bytes.Bytes;
   end record;
   type Thumb_Array is array (1 .. 64) of Thumb;
   Thumbs : Thumb_Array;
   Side_Width : Integer range 150 .. 480 := 200;
   --  The page overview: cells Grid_Cell pixels across for thumbnails Grid_Edge pixels wide, no more of them than the
   --  cache holds; and the sidebar's thumbnails, which grow with its width up to Largest_Thumb.
   Grid_Edge : constant := 160;  Grid_Cell : constant := 184;  Largest_Thumb : constant := 256;
   function Grid_Columns return Positive is (Integer'Max (1, Integer'Min (Thumbs'Length, (Width - 24) / Grid_Cell)));
   function Grid_Rows return Positive is
     (Integer'Max (1, Integer'Min ((Height - 152) / (Grid_Cell + 6), Thumbs'Length / Grid_Columns)));
   function Grid_Left return Natural is ((Width - Grid_Columns * Grid_Cell) / 2);
   function Thumb_Edge return Positive is
     (if Dialog = Page_Grid then Grid_Edge
      else Integer'Min (Largest_Thumb, 96 + Integer'Max (0, Side_Width - 200) / 32 * 32));
   --  Whether the sidebar is drawn: not in focus mode, over a link's address or under the page overview.
   function Sidebar_Shown return Boolean is
     (Sidebar and then not Focused and then Length (Address) = 0 and then Dialog /= Page_Grid);
   --  The height of a thumbnail's row in the sidebar, and how many rows it shows.
   function Thumb_Row return Positive is (Thumb_Edge + 26);
   function Thumb_Rows return Positive is (Integer'Max (1, (Height - 150 - Thumb_Edge) / Thumb_Row + 1));
   --  The bottom bar's zoom slider and layout switcher, where the last frame drew them; a press on the slider drags.
   Slider_X, Slider_Width, Layout_X, Layout_Width : Natural := 0;
   Resize_Side, Slider_Held : Boolean := False;
   Folder : Viewer_Chooser.Listing;
   --  Exports need state and the document's permission to copy its contents.
   function Export_Enabled (Op : Command) return Boolean is
      pragma Unreferenced (Op);
   begin
      return Has_State and then Allowed (App, Tabs (Current).Id, Export_Text);
   end Export_Enabled;
   --  A new document made from the current one needs state and, for an encrypted document, its permission
   --  for Kind of change, as the write checks again once it opens it (Viewer_Copies.May).
   function Change_Enabled (Kind : Viewer_Copies.Change) return Boolean is
     (Has_State and then Allowed (App, Tabs (Current).Id, Read_Page)
      and then Viewer_Copies.May (Viewer_Sessions.Inspect (App, Tabs (Current).Id).Security, Kind));
   --  The attachment of the selected Details row, or 0.
   function Chosen_File return Natural;
   --  Ask where to save an attachment, proposing its safe file name.
   --  @param Index The attachment, as pdflib numbers it.
   --  @param Name Its name.
   procedure Save_File (Index : Positive; Name : String);
   --  The name of the attachment of the selected Details row.
   --  Whether the row chosen in Details is an attached file a copy can leave out.
   function Chosen_Removable return Boolean;
   --  The whole name of the attached file chosen in Details, exact UTF-8.
   function Chosen_Exact_Name return Unbounded_String
     with Pre => Chosen_Removable;
   function Chosen_Name return String
     with Pre => Chosen_File > 0;
   --  The panel entry of the selected Details or Annotations row when copies can change its annotation, or 0.
   function Chosen_Annotation return Natural;
   --  The panel entry of the widget on T's shown page of the form field at panel entry Index, or 0 when the page
   --  has none or the field's widget there cannot be changed.
   function Field_Widget (T : View; Index : Positive) return Natural;
   --  The annotation change whose text the note dialog edits.
   Annotating : Local.Annotation_Change;
   --  The reply the note dialog makes for Reply_Comment: its page, place and the annotation it answers.
   Replying : Local.Mark;
   --  The tab a press on the tab bar went down on, while the button is down.
   Tab_Held : Natural := 0;
   --  The window whose listing the chooser task makes, the one reading aloud,
   --  the one copying a region and the one closing a tab, or 0.
   Browser_Window, Speech_Window, Copy_Window, Closing_Window : Natural := 0;
   --  Opening, switching between and closing windows.
   package Windowing is
      --  Make window This's state the one the code works on.
      --  @param To An open window.
      procedure Switch_To (To : Positive);
      --  The open window that shows a document, or This.
      --  @param Id The document's session.
      --  @return The window.
      function Owner (Id : Session_Id) return Positive;
      --  Show a tab of some window and give that window the keyboard.
      --  @param To The window.
      --  @param Tab Its tab.
      procedure Show_Tab (To, Tab : Positive);
      --  Make the native window or headless renderer of the current window.
      --  @return False when it could not be made.
      function Open_Window return Boolean;
      --  Open a new empty window beside the current one, which stays current.
      --  @param Made The new window, or 0 when no more can open.
      procedure New_Window (Made : out Natural; Wide, High : Natural := 0);
      --  Move the current tab into window To, or into a new window when To is 0.
      --  @param To The window to move it to.
      procedure Move_Tab (To : Natural := 0);
      --  Let go of a tab dragged from the tab bar: over another window it moves
      --  there, well away from the bar into a window of its own.
      --  @param X Where it was let go, in the window's screen coordinates.
      --  @param Y Where it was let go, in the window's screen coordinates.
      --  @param Held The tab, which on its own tab bar takes the place it was let go at.
      procedure Let_Go_Tab (X, Y, Held : Integer);
      --  Take the pointer's moves while a tab is carried, and let go of it on release.
      --  @param E The event.
      --  @return Whether the event was a carried tab's.
      function Carry_Tab (E : Event) return Boolean;
      --  Take the pointer's moves while a thumbnail is held, and on release put its page where it was let go,
      --  or show the page when it was let go where it was picked up.
      --  @param E The event.
      --  @return Whether the event was a held thumbnail's.
      function Carry_Thumb (E : Event) return Boolean;
      --  The place of a tab among the window's open tabs, from 0.
      --  @param I An open tab.
      --  @return Its place.
      function Tab_Place (I : Positive) return Natural;
      --  Move an open tab of the current window to another place among its open tabs.
      --  @param I The tab.
      --  @param Place Its new place, from 0; past the last moves it to the end.
      procedure Place_Tab (I : Positive; Place : Natural);
      --  Close the current window once this pass is over, or quit with the last that shows documents.
      procedure Close_Window;
      --  Show the settings in a window of their own, as Files does; one already open comes to the front.
      procedure Open_Settings_Window;
      --  Release the windows Close_Window marked.
      procedure Release_Closed;
      --  Every open window's count, and whether another window can open.
      --  @return The count.
      function Open_Count return Natural;
      --  Release every window and the shared parts of the desktop.
      procedure Cleanup;
      --  Note every open window's tabs in the preferences, the one with the keyboard first.
      procedure Keep_Session;
      --  Reopen the windows and tabs of the last session that still exist, when no file was given.
      procedure Restore_Session;
   end Windowing;
   use Windowing;
   --  Whether a command can run now.
   function Enabled (Op : Command) return Boolean is separate;
   Limit : constant Time := Clock + Seconds (30);
   Status : Pdflib.Status;
   Has_Page, Waiting : Boolean := False;
   task Browser is
      entry Start (Path : String);
      entry Collect (Value : out Viewer_Chooser.Listing);
   end Browser;
   task body Browser is
      Name : Unbounded_String;
      Data : Viewer_Chooser.Listing;
   begin
      loop
         select
            accept Start (Path : String) do
               Name := To_Unbounded_String (Path);
            end Start;
         or
            terminate;
         end select;
         begin
            Viewer_Chooser.Browse (Data, To_String (Name));
         exception
            when others =>  --  AQ: audited exception boundary. Return a failed listing through Collect.
               Data := (Failed => True, others => <>);
         end;
         select
            accept Collect (Value : out Viewer_Chooser.Listing) do
               Value := Data;
            end Collect;
         or
            terminate;
         end select;
      end loop;
   end Browser;
   procedure Select_Tab (I : Positive) is
   begin
      Clear (Entry_Text);
      Searching := False;
      Drag_Text := False;
      Dialog := Reading_Page;
      if Split and then I not in Left_Tab | Right_Tab then
         if Current = Left_Tab then
            Left_Tab := I;
         else
            Right_Tab := I;
         end if;
      end if;
      Current := I;
      Address := Null_Unbounded_String;
      Info_Scroll := 0;
      Entering := False;
      Zooming := False;
      Win.Dirty := True;
      Message := Null_Unbounded_String;
   end Select_Tab;

   --  Split the view with another open tab, or with the same document opened
   --  again at the same page when it is the only one; or end the split.
   procedure Split_Command is separate;

   procedure Add (Path : String) is
      Id : Session_Id;
   begin
      Open (App, Path, Id, Status);
      Win.Dirty := True;
      if Status /= Success then
         Message := To_Unbounded_String (Text ("limit"));
         return;
      end if;
      for J in Shells'Range loop
         if Shells (J).Live then
            for I in Shells (J).Pages'Range loop
               if Shells (J).Pages (I).Id = Id then
                  Show_Tab (J, I);
                  return;
               end if;
            end loop;
         end if;
      end loop;
      for I in Tabs.all'Range loop
         if Tabs (I).Id = 0 then
            Tabs (I) := (Id => Id, Name => To_Unbounded_String (Ada.Directories.Simple_Name (Path)),
                         Source => To_Unbounded_String (Path), Layout => Mode'Val (Settings.Mode), others => <>);
            Select_Tab (I);
            return;
         end if;
      end loop;
   end Add;

   procedure Geometry_Ready (Version : Stamp; Page : Pages.Page_Descriptor) is
   begin
      Known (Next) := (Version.Id, Version.Document, Page);
      Next := Next mod Known'Last + 1;
      Win.Dirty := True;
   end Geometry_Ready;

   procedure Display
     (Version : Stamp; Request : Tile_Request; Page : Pages.Page_Descriptor;
      Mapping : Viewer_Layout.Placement; Image : Rendering.Surface;
      Outcome : Pdflib.Status; Quality : Diagnostics.Quality_Flags; Fixed : Boolean)
   is
      pragma Unreferenced (Mapping);
      use type Diagnostics.Quality_Flags;
   begin
      Viewer_Images.Put (Pictures, Version, Request, Image, Outcome, Status, Settings.Dark_Pages);
      if Status /= Success then
         Message := To_Unbounded_String (Text ("limit"));
      end if;
      for T of Tabs.all loop
         if T.Id = Version.Id and then T.Page = Page.Index then
            T.Fixed := Fixed;
            T.Warnings := T.Warnings or Quality;
         end if;
      end loop;
      Geometry_Ready (Version, Page);
   end Display;

   --  The position, in the thumbnails' order, of the thumbnail held since a press on it, or 0.
   Thumb_Held : Natural := 0;
   --  Whether Tab's thumbnails are in an order of their own for its Count pages.
   function Arranged (Tab : View; Count : Natural) return Boolean is
     (Count > 0 and then Natural (Tab.Order.Length) = Count);
   --  The page at position Place of Tab's thumbnails.
   function Shown (Tab : View; Place : Positive; Count : Natural) return Positive is
     (if Arranged (Tab, Count) and then Place <= Count then Tab.Order (Place).Page else Place);
   --  The position of Page among Tab's thumbnails.
   function Place_Of (Tab : View; Page : Positive; Count : Natural) return Positive is separate;
   --  Moves the page at thumbnail position From to position To of the current tab.
   procedure Move_Thumb (From, To : Positive) is separate;
   --  The cache slot of Page's thumbnail: by its position among its tab's thumbnails, so the pages shown
   --  together never share one.
   function Thumb_Slot (Version : Stamp; Page : Positive) return Positive is separate;

   procedure Receive_Thumbnail (Version : Stamp; Page, Width, Height : Positive; Data : Byte_Array)
     is separate;

   procedure Receive_Details (Version : Stamp; Value : Viewer_Details.Panel) is separate;

   procedure Receive_Signed (Version : Stamp; Value : Viewer_Signatures.Lists.Vector; Partial : Boolean)
     is separate;

   procedure Receive_Attached (Version : Stamp; Value : Viewer_Attachments.Lists.Vector; Partial : Boolean)
     is separate;

   procedure Receive_Media (Version : Stamp; Value : Viewer_Media.Lists.Vector; Partial : Boolean) is separate;
   --  Put a tab's layer rows, with their current states, into its file rows and its details panel.
   --  @param T The tab.
   --  @param Partial Add a row saying the list is incomplete.
   procedure Show_Layers (T : in out View; Partial : Boolean := False) is separate;
   --  Take in the layers of a document. A list for the version already listed keeps the user's switches.
   --  @param Version The document's version.
   --  @param Value Its layers with their initial states.
   --  @param Partial Whether the listing was incomplete.
   procedure Receive_Layers (Version : Stamp; Value : Viewer_Layers.Lists.Vector; Partial : Boolean) is separate;
   --  Switch layer entry Index of the current tab, unless it is a label or locked, and build its pages again.
   --  @param Index The entry.
   procedure Switch_Layer (Index : Positive) is separate;

   procedure Unavailable (Version : Stamp; Page : Positive; Panel : Boolean) is separate;

   procedure Forget (Tab : in out View) is separate;

   --  A widget's field value: the one entered in the tab, else the document's.
   function Fill_Value (T : View; Item : Viewer_Details.Row) return String is
     (To_String (if T.Fills.Contains (Item.Field_Name) then T.Fills (Item.Field_Name) else Item.State));

   --  The number of options of a choice widget.
   function Choice_Count (Item : Viewer_Details.Row) return Natural is
     (Ada.Strings.Unbounded.Count (Item.Choices, [1 => ASCII.LF]));

   --  An option of a choice widget: its export value, or its shown text.
   function Choice (Item : Viewer_Details.Row; Index : Positive; Export : Boolean) return String is
      Text : constant String := To_String (Item.Choices);
      First : Positive := Text'First;
      Seen : Natural := 0;
   begin
      for I in Text'Range loop
         if Text (I) = ASCII.LF then
            Seen := Seen + 1;
            if Seen = Index then
               declare
                  Line : constant String := Text (First .. I - 1);
                  Tab_At : constant Natural := Ada.Strings.Fixed.Index (Line, [1 => ASCII.HT]);
               begin
                  return (if Tab_At = 0 then Line elsif Export then Line (Line'First .. Tab_At - 1)
                          else Line (Tab_At + 1 .. Line'Last));
               end;
            end if;
            First := I + 1;
         end if;
      end loop;
      return "";
   end Choice;

   --  The shown text of a choice widget's value.
   function Display_Of (Item : Viewer_Details.Row; Value : String) return String is
   begin
      for I in 1 .. Choice_Count (Item) loop
         if Choice (Item, I, Export => True) = Value then
            return Choice (Item, I, Export => False);
         end if;
      end loop;
      return Value;
   end Display_Of;

   --  The values entered in a tab, for a saved copy.
   function Fill_List (T : View) return Pdflib.Annotation_Copies.Fill_Vectors.Vector is
      Result : Pdflib.Annotation_Copies.Fill_Vectors.Vector;
   begin
      for C in T.Fills.Iterate loop
         Result.Append (Pdflib.Annotation_Copies.Field_Fill'(Fill_Maps.Key (C), Fill_Maps.Element (C)));
      end loop;
      return Result;
   end Fill_List;
   --  Queue writing the current tab's marks, fields and annotation changes into its PDF, which the user has
   --  agreed to, or for Save_Pages_In_Place its pages as arranged.
   procedure Save_Into_Source is separate;

   function Here (T : View) return Location is (T.Page, T.Factor, T.Sizing, T.Layout, T.Turn, T.X, T.Y);

   procedure Push (H : in out History; L : Location) is
   begin
      if H.Count = H.Items'Last then
         H.Items (1 .. 127) := H.Items (2 .. 128);
         H.Count := H.Count - 1;
      end if;
      H.Count := H.Count + 1;
      H.Items (H.Count) := L;
   end Push;

   procedure Jump (Page : Natural; Destination : Navigation.Destination := (others => <>)) is separate;
   function Field_Note return String is
      function Image (N : Natural) return String is (Ada.Strings.Fixed.Trim (N'Image, Ada.Strings.Left));
   begin
      if Previewing_Picture then
         return " (" & Text ("picture_opacity") & " " & Image (Place_Opacity) & " %, "
           & Image (Natural (Geometry.Width (Place_Box))) & " x " & Image (Natural (Geometry.Height (Place_Box)))
           & " pt, " & Text ("picture_at") & " " & Image (Natural (Long_Float'Max (0.0, Place_Box.Lower_Left.X))) & ", "
           & Image (Natural (Long_Float'Max (0.0, Place_Box.Lower_Left.Y))) & "). " & Text ("picture_adjust");
      end if;
      if Intent /= Save_Accessible or else Dialog /= Export_Path or else not Describing then
         return "";
      end if;
      declare
         Shown : constant Pdflib.Accessibility.Figure := Accessible_Figures (Accessible_Step - 1);
      begin
         return " (" & Image (Accessible_Step - 1) & " / " & Image (Natural (Accessible_Figures.Length))
           & (if Shown.Page > 0 then ", " & Text ("page") & " " & Image (Shown.Page) else "")
           & (if Shown.Formula then ", " & Text ("accessible_formula") else "") & ")";
      end;
   end Field_Note;

   procedure Follow (Target : Navigation.Link_Target) is separate;
   --  Change a form field of the tab: a check box or radio button at once, a text or choice field
   --  through its dialog.
   --  @param T The tab.
   --  @param Item The field's widget on the shown page.
   --  Keep an entered form value in the tab, in every tab of the same document, and in the
   --  document's saved state when it can be written.
   --  @param T The tab.
   --  @param Name The field's name.
   --  @param Value The entered value.
   procedure Keep_Field (T : in out View; Name : Unbounded_String; Value : Unbounded_String) is
      Slot : constant Natural := T.Slot;
      Kept : Boolean := False;
   begin
      T.Fills.Include (Name, Value);
      if Slot > 0 and then Can_Write and then States (Slot).Loaded and then not States (Slot).Blocked
        and then not States (Slot).Removed
      then
         Kept := Local.Put_Field (States (Slot).Data, To_String (Name), To_String (Value));
         if Kept then
            States (Slot).Due := Time_First;
            for S of Shells loop
               if S.Live then
                  for Other of S.Pages.all loop
                     if Other.Id /= 0 and then Other.Slot = Slot then
                        Other.Fills.Include (Name, Value);
                     end if;
                  end loop;
               end if;
            end loop;
         end if;
      end if;
      Message := To_Unbounded_String
        (Text (if Kept and then States (Slot).Data.Encrypted then "field_held"
               elsif Kept then "field_kept" else "field_changed"));
   end Keep_Field;
   procedure Change_Field (T : in out View; Item : Viewer_Details.Row) is separate;

   --  Show the folder at Path in the chooser, read off the GUI thread; with Visit, Back returns to the one shown.
   procedure Browse (Path : String; Visit : Boolean := False) is separate;
   --  What a press on a part of the chooser does, from a click, a key or a screen reader; N is its node, if any.
   procedure Chooser_Press (Part : Chooser_Part; N : Natural := 0) is separate;

   procedure Receive_Text (Version : Stamp; Value : VT.Reply) is separate;
   procedure Select_Text (First, Last : VT.Caret; Center : Boolean := False) is
      T : View renames Tabs (Current);
      R : Reading renames T.Reader;
   begin
      R.Selection := (others => <>);
      R.Center := Center;
      Request_Text (App, T.Id, (Kind => VT.Select_Range, First => First, Last => Last,
                    Invisible => R.Query.Invisible, others => <>), Status);
      R.Selecting := Status = Success;
      if not R.Selecting then
         Message := To_Unbounded_String (Text ("limit"));
      end if;
   end Select_Text;

   procedure Advance_Search is separate;
   function Position_Of (Tab : View) return Local.Position is
     ((Tab.Page, Inverse (Tab.Mapping, (Long_Float (Width) / 2.0, Long_Float (Height) / 2.0)),
       Tab.Factor, Tab.Turn, Mode'Pos (Tab.Layout), Fit_Mode'Pos (Tab.Sizing)));
   --  Give new text to, remove or restore the selected annotation of the document, in copies only.
   procedure Annotation_Action (Op : Command) is separate;
   --  The crops of a tab, in any window, showing the PDF at Path, or none.
   function Crops_Of (Path : String) return Pdflib.Page_Copies.Choice_Vectors.Vector is separate;
   --  The current tab's crops in its document's private state, where it has one.
   procedure Keep_Crops is separate;
   --  Crop mode, forgetting the crops, and adding, renaming and removing outline entries.
   procedure Page_Edit (Op : Command) is separate;
   --  Sets a link over Area, in default user space, on Page, then asks for its target and the new PDF.
   procedure Start_Link (Page : Positive; Area : Geometry.Rectangle) is separate;
   --  Sets a new form field over Area, in default user space, on Page, as Area_For says, then asks for its name and
   --  the new PDF.
   procedure Start_Field (Page : Positive; Area : Geometry.Rectangle) is separate;
   --  Places the signature picture where the page is clicked next, every other page mode off.
   procedure Start_Signing is separate;
   --  The signature picture, fitted into a box of Signature_Width by Signature_Height points with its proportions,
   --  centred on the canonical point At_Point of the current page, as a new mark; later dragged like a drawing.
   procedure Sign_At (At_Point : Geometry.Point) is separate;
   --  SVG, a signature picture made in the viewer, kept in a new file of Signature_Folder; its path, or empty
   --  when it could not be written.
   function Keep_Signature (SVG : String) return String is separate;
   --  The ink marks drawn since Draw_Signature, on the page of the first of them, kept as an SVG file in
   --  Signature_Folder that becomes the signature picture, and replaced by a signature mark that shows it.
   procedure Finish_Sketch is separate;
   --  Show Value in the sidebar, opening it.
   procedure Set_Section (Value : Section);
   procedure Mark_Action (Op : Command) is separate;
   --  The new outline entry's title, or the chosen entry's new title, from the note dialog.
   procedure Keep_Outline_Title (Title : String) is separate;
   procedure Handle_Dialog (E : Event) is separate;
   procedure Start_Presentation is separate;
   procedure Stop_Presentation is separate;

   --  The distance between the two measured points in millimetres, inches
   --  and points.
   function Measured return String is
      Points : constant Long_Float := Viewer_Measure.Distance (Measure_From, Measure_To);
      Mark : constant String := Text ("decimal_mark");
   begin
      return Text ("distance") & " " & Viewer_Measure.Decimal (Points * 25.4 / 72.0, Mark) & " mm   "
        & Viewer_Measure.Decimal (Points / 72.0, Mark) & " in   " & Viewer_Measure.Decimal (Points, Mark) & " pt";
   end Measured;

   procedure Set_Section (Value : Section) is
   begin
      Panel_Mode := Value;
      Sidebar := True;
      Focused := False;
      Tabs (Current).Row := (if Value = Results then Integer'Max (1, Tabs (Current).Reader.Chosen) else 1);
      Tabs (Current).Thumb_Keys := Value = Thumbnails;
      Win.Dirty := True;
   end Set_Section;
   procedure Set_Zoom (Factor : Zoom) is
      T : View renames Tabs (Current);
   begin
      if T.Mapping.Width > 0 then
         T.Target := (Long_Float (Width) / 2.0, Long_Float (Height) / 2.0);
         T.Anchor_Point := Inverse (T.Mapping, T.Target);
         T.Pinned := True;
      end if;
      T.Factor := Factor;
      T.Sizing := Free;
      T.Failed := False;
      Message := Null_Unbounded_String;
      Move_View (App, T.Id);
   end Set_Zoom;
   --  The settings panel's fields again, after a change from it or from a command.
   procedure Refresh_Settings is separate;
   procedure Execute (Op : Command) is separate;
   --  A key, character, click or wheel turn in the settings panel; each change is in force and saved at once.
   procedure Settings_Key (E : Event) is separate;
   --  The page overview's keys, clicks and wheel: arrows choose a page, Enter or a click shows it, Esc closes.
   procedure Overview_Key (E : Event) is separate;
   package Sidebar_Lists is
      function Row_Count return Natural;
      function Source_Row (Number : Positive) return Positive;
      procedure Pick_Row (Number : Positive; Activate : Boolean);
   end Sidebar_Lists;
   package body Sidebar_Lists is separate;
   use Sidebar_Lists;

   function Chosen_File return Natural is
      T : View renames Tabs (Current);
   begin
      if Panel_Mode /= Details or else T.Id = 0 or else T.Row > Row_Count then
         return 0;
      end if;
      return T.Panel.Entries (Source_Row (T.Row)).File;
   end Chosen_File;

   procedure Save_File (Index : Positive; Name : String) is
      Safe : constant String := Viewer_Attachments.File_Name (Name);
   begin
      Intent := Save_Attachment;
      Editing := 0;
      Origin := 0;
      Mark_Index := Index;
      Saved_Extension := To_Unbounded_String (Ada.Directories.Extension (Safe));
      Field := Wide.To_Unbounded_Wide_Wide_String (UTF.Decode (Safe));
      Caret := Wide.Length (Field);
      Dialog := Export_Path;
   end Save_File;

   function Field_Widget (T : View; Index : Positive) return Natural is
   begin
      if T.Panel.Page = T.Page then
         for I in 1 .. T.Panel.Entries.Last_Index loop
            if Viewer_Details."=" (T.Panel.Entries (I).Category, Viewer_Details.Widget)
              and then T.Panel.Entries (I).Position > 0
              and then T.Panel.Entries (I).Field_Name = T.Panel.Entries (Index).Field_Name
            then
               return I;
            end if;
         end loop;
      end if;
      return 0;
   end Field_Widget;

   function Chosen_Annotation return Natural is
      T : View renames Tabs (Current);
      Index : Positive;
   begin
      if Panel_Mode not in Details | Annotations or else T.Id = 0 or else T.Row > Row_Count then
         return 0;
      end if;
      Index := Source_Row (T.Row);
      if Viewer_Details."=" (T.Panel.Entries (Index).Category, Viewer_Details.Field) then
         --  A form field stands for its widget on the shown page.
         return Field_Widget (T, Index);
      end if;
      return (if T.Panel.Entries (Index).Category in Viewer_Details.Annotation | Viewer_Details.Link
                and then T.Panel.Entries (Index).Position > 0 then Index else 0);
   end Chosen_Annotation;

   function Chosen_Exact_Name return Unbounded_String is
     (Tabs (Current).Panel.Entries (Source_Row (Tabs (Current).Row)).Full_Text);
   function Chosen_Removable return Boolean is
     (Panel_Mode = Details and then Tabs (Current).Id /= 0 and then Tabs (Current).Row <= Row_Count
      and then Tabs (Current).Panel.Entries (Source_Row (Tabs (Current).Row)).Removable);
   function Chosen_Name return String is
     (To_String (Tabs (Current).Panel.Entries (Source_Row (Tabs (Current).Row)).Field_Name));
   procedure Synchronize is separate;
   procedure Handle (E : Event) is separate;
   function Frame return GPU.Submission_Batch is separate;

   procedure Dispatch (Index : Natural; Kind : A11y.Hosts.Request_Kind) is separate;
   procedure Service_Accessibility is separate;
   package body Windowing is separate;

   --  Take the workers' results, each into the window that shows its document.
   procedure Poll_Results is separate;
   procedure Tick is separate;
   procedure Load_Preferences is
   begin
      if Persistent then
         declare
            Init : Transfer;
         begin
            Writer.Start_Work (Init);
            Writer.Finish (Init);
            Settings := Init.Config;
            Pen.Color := Settings.Pen_Color;
            Pen.Width := Settings.Pen_Width;
            Can_Write := Init.Locked;
            Anchors := Init.Anchors;
            Width := Settings.Width;
            Height := Settings.Height;
            Window_Width := Settings.Width;
            Window_Height := Settings.Height;
            if not Can_Write then
               Message := To_Unbounded_String (Text ("read_only"));
            end if;
         end;
      end if;
   end Load_Preferences;

   --  Make window I current, follow its close button and keyboard focus, and run its tick.
   procedure Tick_Window (I : Positive) is
   begin
      Switch_To (I);
      if not Headless and then W.Should_Close (Native) then
         W.Set_Should_Close (Native, False);
         Close_Window;
      elsif not Headless and then W.Focused (Native) and then Focus_Window /= I then
         Focus_Window := I;
         Clear (Entry_Text);
      end if;
      if not Shells (I).Doomed then
         Tick;
      end if;
      --  The pointer has rested on the toolbar long enough for a tooltip: draw it once.
      if not Shells (I).Doomed and then Win.Inside and then not Win.Tipped and then Win.Y < Toolbar_Band
        and then Clock - Win.Rest >= Tip_Delay
      then
         Win.Tipped := True;
         Win.Dirty := True;
      end if;
   end Tick_Window;

   procedure Event_Loop is
   begin
      while not Done loop
         exit when (Smoke or else Headless) and then Clock >= Limit;
         for I in Shells'Range loop
            if Shells (I).Live and then not Shells (I).Doomed and then not Done then
               Tick_Window (I);
            end if;
         end loop;
         Release_Closed;
         if not Done then
            if Headless then
               delay 0.002;
            else
               GPU.Wait_For_Events
                 (if Pending (App) > 0 or else Viewer_Players.State (Player) = Viewer_Players.Playing then 0.008
                  else 0.05);
            end if;
         end if;
      end loop;
   end Event_Loop;

begin
   Start (App, Hostkit.Resources.Beside_Executable ("share/fonts/urw-base35"), Status);
   if Status /= Success or else Guikit.Text.Initialize
     (Font, Viewer_Window.Interface_Font, Fallback_Faces) /= Text_Render_Success
   then
      Cleanup;
      return False;
   end if;
   Load_Preferences;
   Viewer_SyncTeX.Split_Target (Source_Target, Forward_File, Forward_Line);
   if not Finder_Test then
      for Path of Files loop
         Add (Path);
      end loop;
   end if;
   if Open_Window then
      Restore_Session;
      Event_Loop;
   end if;
   Cleanup;
   return (if Headless or else Smoke then Verified else Presented);
exception
   when others =>  --  AQ: audited exception boundary. Stop child tasks before propagating a frame failure.
      Cleanup;
      raise;
end Show;
