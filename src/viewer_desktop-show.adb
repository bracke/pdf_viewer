separate (Viewer_Desktop)
function Show
  (Files : Viewer_Chooser.Paths.Vector; Text : not null access function (Key : String) return String;
   Headless, Smoke : Boolean;
      Observe : access procedure
        (Active : Viewer_Sessions.Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Input) := null;
      State_Directory : String := "";
      Set_Locale : access procedure (Code : String) := null;
      Observe_Tree : access procedure (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) := null;
      Source_Target : String := "")
      return Boolean
is
   Finder_Test : constant Boolean := Smoke and then not Headless and then Hostkit.Host.Current = Hostkit.Host.MacOS;
   App : Controller;
   Pictures : Viewer_Images.Cache;
   Font : Guikit.Text.Renderer;
   Device : GPU.Vulkan_Renderer;
   Win : aliased Window;
   Native : constant W.Window_Reference := W.Window (Win)'Unchecked_Access;
   Started, Watching, Presented, Verified, Done : Boolean := False;
   Width : Positive := 1024;
   Height : Positive := 768;
   --  The window's size in screen coordinates, as W.Init takes it and the
   --  settings keep it. Width and Height are the framebuffer's pixels.
   Window_Width : Positive := 1024;
   Window_Height : Positive := 768;
   Scale : Density := 1.0;
   Tabs : Views;
   Current : Positive := 1;
   Tab_Span : constant Positive := 154;
   function First_Tab return Positive is
      Start : Positive := Current;
      Remaining : Natural := Integer'Max (0, Width / Tab_Span - 1);
   begin
      while Start > Tabs'First and then Remaining > 0 loop
         Start := Start - 1;
         if Tabs (Start).Id /= 0 then
            Remaining := Remaining - 1;
         end if;
      end loop;
      return Start;
   end First_Tab;
   type Request_Kind is (Startup, Preferences, Restore, Commit, Erase, Write_JSON, Write_MD, Write_PDF,
                         Write_PNG, Write_Copy, Write_Attachment, Add_Trust, Remove_Trust,
                         Clear_Trust);
   type Transfer is record
      Kind : Request_Kind := Startup;
      Slot : Natural := 0;
      Page : Positive := 1;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector;
      Anchors : Viewer_Signatures.Anchor_Lists.Vector;
      Data : Local.Snapshot;
      Config : Viewer_Settings.Config;
      Result : Local.Outcome := Local.Missing;
      Source, Target, Extension : Unbounded_String;
      Replace, Permitted, Locked : Boolean := False;
   end record;
   --  Write a user-selected file on the writer task.
   --  @param Store Private directory to protect.
   --  @param Item The request, one of the Write kinds.
   --  @return Its outcome.
   function Export_File (Store : Viewer_Files.Owner; Item : Transfer) return Local.Outcome is separate;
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
   type Binding_Kind is (Passive, Invoke, Switch_Tab, Open_Link, Pick, Read_Document, Fill_Widget, Pick_File);
   type Binding is record
      Kind : Binding_Kind := Passive;
      Index : Natural := 0;
   end record;
   Actions : array (1 .. 512) of Binding;
   Access_Focus : Natural := 0;
   Published_Tab : Session_Id := 0;
   Attached, Bridge_Failed, RTL : Boolean := False;
   Edit_Keys : Viewer_Settings.Shortcuts;
   procedure Language is
      Code : constant String :=
        (case Settings.Locale is
            when Config.Automatic => "",
            when Config.English => "en",
            when Config.Danish => "da",
            when Config.German => "de",
            when Config.French => "fr",
            when Config.Spanish => "es",
            when Config.Swedish => "sv",
            when Config.Norwegian => "nb",
            when Config.Arabic => "ar");
      Locale : constant String :=
        (if Code = "" then Messages.Program_Locale.Detected (Hostkit.Host.Native_Locale) else Code);
   begin
      RTL := Locale'Length >= 2 and then Locale (Locale'First .. Locale'First + 1) in "ar" | "he" | "fa" | "ur";
      if Set_Locale /= null then
         Set_Locale (Code);
      end if;
   end Language;
   Persistent : constant Boolean := State_Directory /= "" or else (not Headless and then not Smoke);
   Writer_Busy, Can_Write, Settings_Dirty : Boolean := False;
   type Dialog_Kind is (Reading_Page, Mark_List, Edit_Note, Recent_List, Trust_List, Confirm_Action, Export_Path,
                        Confirm_Overwrite, Save_Error, Bind_Keys, Fill_Text, Fill_Choice);
   --  The widget whose field the fill dialog changes.
   Filling : Viewer_Details.Row;
   Dialog, Interrupted : Dialog_Kind := Reading_Page;
   Intent : Command := Bookmark_Page;
   Mark_Index : Positive := 1;
   --  The drawing tool and what it is drawing.
   Pen : Viewer_Drawings.Draft;
   --  The catalog key that names the text field of a note or path dialog.
   function Field_Hint return String is
     (if Dialog = Edit_Note then (if Pen.Boxing then "text_box" else "note") elsif Dialog = Fill_Text then "fill_text"
      elsif Intent = Trust_Certificate then "trust_hint"
      elsif Intent = Save_Attachment then "attachment_hint" else "export_hint");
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
   Pending_Recent : Unbounded_String;
   Failed_Slot : Natural := 0;
   Preferences_Paused : Boolean := False;
   Queued, Writing_Action, Closing, Exiting, Discarding : Boolean := False;
   function Dirty (S : Record_State) return Boolean is (S.Data.Revision > S.Data.Saved);
   function Has_State return Boolean is
     (Tabs (Current).Slot > 0 and then States (Tabs (Current).Slot).Loaded
      and then not States (Tabs (Current).Slot).Blocked and then not States (Tabs (Current).Slot).Removed);
   function Can_Edit return Boolean is (Can_Write and then Has_State);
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
   Searching, Drag_Text : Boolean := False;
   Draft : VT.Request;
   Drag_Start : VT.Caret;
   type Visible_Page is record
      Id : Session_Id;
      Page : Positive;
      Mapping : Placement;
   end record;
   Visible : array (1 .. 41) of Visible_Page;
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
   Lens_Pages : array (1 .. 4) of Lens_Page;
   Lens_Count : Natural := 0;
   Highlight : Command := Choose;
   function Menu_First return Positive is
     (Integer'Max (1, Command'Pos (Highlight) - Integer'Max (0, (Height - 162) / 26)));
   Panel_Mode : Section := Thumbnails;
   function Section_Key return String is
     (case Panel_Mode is
         when Thumbnails => "thumbnails", when Details => "details", when Contents => "outline",
         when Annotations => "show_annotations", when Marks => "browse_marks", when Results => "show_results");
   function Paired (Page : Positive) return Boolean is (Page > 1 or else not Settings.Separate_Cover);
   function Spread_Start (Page : Positive) return Positive is
     (if not Paired (Page) then 1 elsif Settings.Separate_Cover then Page - Page mod 2
      else Page - (Page - 1) mod 2);
   procedure Edit (Value : in out Wide.Unbounded_Wide_Wide_String; E : Event; Max : Positive;
                   Numeric : Boolean := False) is separate;
   function Display_Field (Value : Wide.Unbounded_Wide_Wide_String; Pixels : Natural) return String is
      S : constant Wide_Wide_String := Wide.To_Wide_Wide_String (Value);
      L : constant Natural := Natural'Min (S'Length, Natural'Min (Caret, Origin));
      R : constant Natural := Natural'Min (S'Length, Natural'Max (Caret, Origin));
      Span : constant Positive := Integer'Max (1, (Pixels - 80) / 18);
      Left : constant Natural := Integer'Max (0, Integer'Min (Caret, S'Length) - Span);
      Start : constant Natural := Natural'Max (Left, L);
   begin
      return UTF.Encode ((if Left > 0 then "..." else "") & S (Left + 1 .. Start)
                         & (if L = R then "|" else "[" & S (Start + 1 .. R) & "]") & S (R + 1 .. S'Last));
   end Display_Field;
   Address : Unbounded_String;
   Address_Shown : Boolean := False;
   function Columns return Positive is (Integer'Max (1, (Width - 80) / 20));
   function Address_Lines return Natural is ((Length (Address) + Columns - 1) / Columns);
   function Can_Launch return Boolean is
     (not Headless and then Hostkit.Host.Current /= Hostkit.Host.Unsupported and then Height >= 270
      and then (Hostkit.Host.Current /= Hostkit.Host.Windows or else Length (Address) <= 259)
      and then Width >= 320 and then 240 + 26 * Address_Lines <= Height);
   type Thumb is record
      Version : Stamp;
      Page : Natural := 0;
      Width, Height : Natural := 0;
      Bytes : Guikit.Shared_Bytes.Bytes;
   end record;
   Thumbs : array (1 .. 12) of Thumb;
   Side_Width : Integer range 150 .. 480 := 200;
   Resize_Side : Boolean := False;
   Folder : Viewer_Chooser.Listing;
   function Document_Enabled (Op : Command) return Boolean is
     (case Op is
         when Mark_Text => Can_Edit and then not Tabs (Current).Reader.Selection.Boxes.Is_Empty,
         when Copy_Region => Allowed (App, Tabs (Current).Id, Copy_Text),
         when Copy_Selection => Allowed (App, Tabs (Current).Id, Copy_Text)
           and then Length (Tabs (Current).Reader.Selection.Content) > 0,
         when Next_Match | Previous_Match => not Tabs (Current).Reader.Hits.Is_Empty,
         when Find_Text => Allowed (App, Tabs (Current).Id, Search_Page),
         when Go_Back => Tabs (Current).Past.Count > 0,
         when Go_Forward => Tabs (Current).Future.Count > 0,
         when Reload => Allowed (App, Tabs (Current).Id, Reopen),
         when others => Allowed (App, Tabs (Current).Id, Read_Page));
   --  Exports need state and the document's permission; a PDF copy also an unprotected document.
   function Export_Enabled (Op : Command) return Boolean is
     (Has_State and then Allowed (App, Tabs (Current).Id, Export_Text)
      and then (Op in Export_JSON | Export_MD or else not States (Tabs (Current).Slot).Data.Encrypted));
   --  The attachment of the selected Details row, or 0.
   function Chosen_File return Natural;
   --  Ask where to save an attachment, proposing its safe file name.
   --  @param Index The attachment, as pdflib numbers it.
   --  @param Name Its name.
   procedure Save_File (Index : Positive; Name : String);
   --  The name of the attachment of the selected Details row.
   function Chosen_Name return String
     with Pre => Chosen_File > 0;
   --  Whether a command that writes a file or the trusted certificates can run.
   function Saving_Enabled (Op : Command) return Boolean is
     (case Op is
         when Export_JSON | Export_MD | Export_PDF | Export_Page => Export_Enabled (Op),
         when Save_Copy => Has_State and then not States (Tabs (Current).Slot).Data.Encrypted,
         when Save_Attachment => Chosen_File > 0 and then Export_Enabled (Save_Copy),
         when Trust_Certificate => Can_Write,
         when Trusted_List => Persistent,
         when Forget_Trust => Can_Write and then not Anchors.Is_Empty,
         when others => False);
   function Enabled (Op : Command) return Boolean is
     (case Op is
         when Choose | Menu | Quit | Full_Screen | Toggle_Sidebar | Focus => True,
         when Close_Tab | Next_Tab | Previous_Tab => Tabs (Current).Id /= 0,
         when Change_Theme | Change_Language | Shortcuts | Toggle_Reload | Toggle_Dark | Pen_Color | Pen_Width => True,
         when Recent_Files => not Settings.Recent.Is_Empty,
         when Clear_Recent => Can_Write and then Settings.Writable and then not Settings.Recent.Is_Empty,
         when Bookmark_Page | Add_Note | Reset_Marks | Forget_State => Can_Edit,
         when Draw_Ink .. Draw_Arrow => Can_Edit and then Tabs (Current).Mapping.Width > 0,
         when Browse_Marks => Has_State,
         when Export_JSON .. Forget_Trust => Saving_Enabled (Op),
         when others => Document_Enabled (Op));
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
      Information := False;
      Entering := False;
      Zooming := False;
      Win.Dirty := True;
      Message := Null_Unbounded_String;
   end Select_Tab;

   --  Split the view with another open tab, or with the same document opened
   --  again at the same page when it is the only one; or end the split.
   procedure Split_Command is
      Id : Session_Id;
      Other : Natural := 0;
   begin
      if Split then
         Split := False;
         Message := To_Unbounded_String (Text ("split_off"));
         return;
      end if;
      for I in Tabs'Range loop
         if I /= Current and then Tabs (I).Id /= 0 and then Other = 0 then
            Other := I;
         end if;
      end loop;
      if Other = 0 then
         Open (App, To_String (Tabs (Current).Source), Id, Status, Again => True);
         for I in Tabs'Range loop
            if Status = Success and then Tabs (I).Id = 0 and then Other = 0 then
               Other := I;
               Tabs (I) := (Id => Id, Name => Tabs (Current).Name, Source => Tabs (Current).Source,
                            Layout => Tabs (Current).Layout, Page => Tabs (Current).Page, others => <>);
            end if;
         end loop;
      end if;
      if Other = 0 then
         Message := To_Unbounded_String (Text ("limit"));
         return;
      end if;
      Split := True;
      Left_Tab := Current;
      Right_Tab := Other;
      Win.Dirty := True;
      Message := To_Unbounded_String (Text ("split_on"));
   end Split_Command;

   procedure Add (Path : String) is
      Id : Session_Id;
   begin
      Open (App, Path, Id, Status);
      Win.Dirty := True;
      if Status /= Success then
         Message := To_Unbounded_String (Text ("limit"));
         return;
      end if;
      for I in Tabs'Range loop
         if Tabs (I).Id = Id then
            Select_Tab (I);
            return;
         end if;
      end loop;
      for I in Tabs'Range loop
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
      for T of Tabs loop
         if T.Id = Version.Id and then T.Page = Page.Index then
            T.Fixed := Fixed;
            T.Warnings := T.Warnings or Quality;
         end if;
      end loop;
      Geometry_Ready (Version, Page);
   end Display;

   procedure Receive_Thumbnail (Version : Stamp; Page, Width, Height : Positive; Data : Byte_Array) is
      Bytes : Byte_Vectors.Vector;
      Pixels : Byte_Array := Data;
   begin
      if Width <= 96 and then Height <= 96 and then Data'Length = Width * Height * 4 then
         if Settings.Dark_Pages then
            Viewer_Images.Darken (Pixels);
         end if;
         for B of Pixels loop
            Bytes.Append (B);
         end loop;
         Thumbs (1 + Page mod Thumbs'Length) := (Version, Page, Width, Height, Guikit.Shared_Bytes.To_Shared (Bytes));
         Win.Dirty := True;
      end if;
   end Receive_Thumbnail;

   procedure Receive_Details (Version : Stamp; Value : Viewer_Details.Panel) is
   begin
      for T of Tabs loop
         if T.Id = Version.Id and then T.Page = Value.Page then
            T.Panel := Value;
            T.Panel.Entries.Prepend_Vector (T.Files);
            T.Panel.Entries.Prepend_Vector (T.Signatures);
            if Panel_Mode not in Results | Marks then
               T.Row := 1;
            end if;
            Win.Dirty := True;
         end if;
      end loop;
   end Receive_Details;

   function Signature_Caption (S : Viewer_Signatures.Summary) return String is
      use type Pdflib.Signatures.Signature_Kind;
      function Part (Present : Boolean; Value : String) return String is (if Present then "  " & Value else "");
   begin
      return Text (case S.Result is
                      when Viewer_Signatures.Valid => "signature_valid",
                      when Viewer_Signatures.Unverified_Signer => "signature_unverified",
                      when Viewer_Signatures.Invalid => "signature_invalid",
                      when Viewer_Signatures.Not_Checked => "signature_unchecked")
        & Part (S.Kind = Pdflib.Signatures.Document_Timestamp, Text ("signature_timestamp"))
        & Part (S.Kind = Pdflib.Signatures.Certification, Text ("signature_certified"))
        & Part (Length (S.Signer) > 0, To_String (S.Signer)) & Part (Length (S.Time) > 0, To_String (S.Time))
        & Part (Length (S.Reason) > 0, To_String (S.Reason))
        & Part (S.Changed_Later, Text ("signature_changed_later")) & Part (S.Weak, Text ("signature_weak"))
        & Part (S.Unrevoked_Unknown, Text ("signature_revocation_unknown"));
   end Signature_Caption;

   procedure Receive_Signed (Version : Stamp; Value : Viewer_Signatures.Lists.Vector; Partial : Boolean) is
   begin
      for I in Tabs'Range loop
         if Tabs (I).Id = Version.Id and then Tabs (I).Signed_Document = Version.Document then
            declare
               T : View renames Tabs (I);
            begin
               T.Signatures.Clear;
               for S of Value loop
                  T.Signatures.Append
                    (Viewer_Details.Row'(Category => Viewer_Details.Signature,
                                         Caption => To_Unbounded_String (Signature_Caption (S)),
                                         Field_Name => S.Field, others => <>));
               end loop;
               if Partial then
                  T.Signatures.Append
                    (Viewer_Details.Row'(Category => Viewer_Details.Signature,
                                         Caption => To_Unbounded_String (Text ("signatures_partial")),
                                         others => <>));
               end if;
               if T.Panel.Page > 0 then
                  T.Panel.Entries.Prepend_Vector (T.Signatures);
               end if;
               if I = Current and then not Value.Is_Empty then
                  Message := To_Unbounded_String (Text ("signatures_found"));
               end if;
               Win.Dirty := True;
            end;
         end if;
      end loop;
   end Receive_Signed;

   function File_Caption (F : Viewer_Attachments.Summary) return String is
      function Part (Present : Boolean; Value : String) return String is (if Present then "  " & Value else "");
      function Count (N : Pdflib.Byte_Count) return String is
        (Ada.Strings.Fixed.Trim (N'Image, Ada.Strings.Left));
      function Size return String is
        (if F.Size >= 1_048_576 then Count (F.Size / 1_048_576) & " MiB"
         elsif F.Size >= 1024 then Count (F.Size / 1024) & " KiB" else Count (F.Size) & " B");
   begin
      return Text (if F.Embedded then "attachment" else "attachment_external") & "  " & To_String (F.Name)
        & Part (F.Size_Known, Size) & Part (F.Page > 0, Text ("page") & Natural'Image (F.Page))
        & Part (Length (F.Description) > 0, To_String (F.Description));
   end File_Caption;

   procedure Receive_Attached (Version : Stamp; Value : Viewer_Attachments.Lists.Vector; Partial : Boolean) is
   begin
      for I in Tabs'Range loop
         if Tabs (I).Id = Version.Id and then Tabs (I).Signed_Document = Version.Document then
            declare
               T : View renames Tabs (I);
            begin
               T.Files.Clear;
               for F of Value loop
                  T.Files.Append
                    (Viewer_Details.Row'(Category => Viewer_Details.Attachment,
                                         Caption => To_Unbounded_String (File_Caption (F)),
                                         Field_Name => F.Name, File => (if F.Embedded then F.Index else Natural'(0)),
                                         File_Page => (if F.Placed then F.Page else 0), Bounds => F.Rect,
                                         others => <>));
               end loop;
               if Partial then
                  T.Files.Append
                    (Viewer_Details.Row'(Category => Viewer_Details.Attachment,
                                         Caption => To_Unbounded_String (Text ("attachments_partial")),
                                         others => <>));
               end if;
               if T.Panel.Page > 0 then
                  T.Panel.Entries.Prepend_Vector (T.Files);
               end if;
               if I = Current and then not Value.Is_Empty then
                  Message := To_Unbounded_String (Text ("attachments_found"));
               end if;
               Win.Dirty := True;
            end;
         end if;
      end loop;
   end Receive_Attached;

   procedure Unavailable (Version : Stamp; Page : Positive; Panel : Boolean) is
   begin
      if Panel then
         Receive_Details (Version, (Page => Page, Partial => True, others => <>));
      else
         Thumbs (1 + Page mod Thumbs'Length) := (Version, Page, others => <>);
      end if;
      Win.Dirty := True;
   end Unavailable;

   procedure Forget (Tab : in out View) is
   begin
      for T of Thumbs loop
         if T.Version.Id = Tab.Id then
            T := (others => <>);
         end if;
      end loop;
      Tab.Slot := 0;
      Tab.Restored := False;
      Tab.Spoken := Null_Unbounded_String;
      Tab.Spoken_Page := 0;
      Tab.Reader := (others => <>);
      Tab.Panel := (others => <>);
      Tab.Fills.Clear;
      Tab.Signatures.Clear;
      Tab.Files.Clear;
      Tab.Signed_Document := 0;
      Tab.Past.Count := 0;
      Tab.Future.Count := 0;
      Viewer_Images.Retire (Pictures, Tab.Id);
   end Forget;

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
            for Other of Tabs loop
               if Other.Id /= 0 and then Other.Slot = Slot then
                  Other.Fills.Include (Name, Value);
               end if;
            end loop;
         end if;
      end if;
      Message := To_Unbounded_String (Text (if Kept then "field_kept" else "field_changed"));
   end Keep_Field;
   procedure Change_Field (T : in out View; Item : Viewer_Details.Row) is separate;

   procedure Browse (Path : String) is
   begin
      if not Browsing then
         Browser.Start (Path);
         Choosing := True;
         Browsing := True;
      end if;
   end Browse;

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
   procedure Mark_Action (Op : Command) is separate;
   procedure Handle_Dialog (E : Event) is separate;
   procedure Start_Presentation is
      T : View renames Tabs (Current);
   begin
      Presenting := True;
      Advancing := False;
      Presented_Layout := T.Layout;
      Presented_Sizing := T.Sizing;
      Presented_Factor := T.Factor;
      T.Layout := Single;
      T.Sizing := Whole;
      T.X := 0.0;
      T.Y := 0.0;
      T.Pinned := False;
      Focused := True;
      Presented_Full_Screen := not Headless and then not W.Full_Screen.Is_Full_Screen (Native);
      if Presented_Full_Screen then
         W.Full_Screen.Enter (Native, Win.Saved);
      end if;
      Move_View (App, T.Id);
      Message := To_Unbounded_String (Text ("present_hint"));
   end Start_Presentation;

   procedure Stop_Presentation is
      T : View renames Tabs (Current);
   begin
      Presenting := False;
      Advancing := False;
      Focused := False;
      T.Layout := Presented_Layout;
      T.Sizing := Presented_Sizing;
      T.Factor := Presented_Factor;
      if T.Layout in Spread | Continuous_Spread then
         T.Page := Spread_Start (T.Page);
      end if;
      T.X := 0.0;
      T.Y := 0.0;
      if Presented_Full_Screen and then W.Full_Screen.Is_Full_Screen (Native) then
         W.Full_Screen.Leave (Native, Win.Saved);
      end if;
      Presented_Full_Screen := False;
      Move_View (App, T.Id);
      Message := Null_Unbounded_String;
   end Stop_Presentation;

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
   procedure Execute (Op : Command) is separate;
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

   function Chosen_Name return String is
     (To_String (Tabs (Current).Panel.Entries (Source_Row (Tabs (Current).Row)).Field_Name));
   procedure Synchronize is separate;
   procedure Handle (E : Event) is separate;
   function Frame return GPU.Submission_Batch is separate;

   procedure Dispatch (Index : Natural; Kind : A11y.Hosts.Request_Kind) is separate;
   procedure Service_Accessibility is separate;
   procedure Cleanup is
   begin
      Clear (Entry_Text);
      if Attached then
         Attached := False;
         Access_Session.Forget (1);
         Access_Session.Stop;
      end if;
      Shutdown (App);
      if Headless and then Smoke then
         GPU.Shutdown (Device);
      end if;
      if Started then
         Started := False;
         GPU.Shutdown (Device);
         if Watching then
            Paths.Forget (Native);
         end if;
         if W.Initialized (Native) then
            W.Destroy (Native);
         end if;
         Glfw.Shutdown;
      end if;
   end Cleanup;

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

   function Open_Window return Boolean is
   begin
      if Headless and then Smoke then
         if GPU.Initialize_Headless (Device, Width, Height) /= GPU.Vulkan_Swapchain_Ready then
            return False;
         end if;
         GPU.Set_Readback_Enabled (Device, True);
      elsif not Headless then
         if not Glfw.Open_Requests.Install and then Hostkit.Host.Current = Hostkit.Host.MacOS and then Smoke then
            return False;
         end if;
         Glfw.Init;
         Started := True;
         GPU.Configure_Window_Hints (Resizable => True, Visible => True);
         Access_Session.Start;
         Attached := True;
         W.Init (Native, Glfw.Size (Width), Glfw.Size (Height), Text ("title"));
         W.Enable_Callback (Native, W.Callbacks.Refresh);
         W.Enable_Callback (Native, W.Callbacks.Key);
         W.Enable_Callback (Native, W.Callbacks.Char);
         W.Enable_Callback (Native, W.Callbacks.Mouse_Position);
         W.Enable_Callback (Native, W.Callbacks.Mouse_Button);
         W.Enable_Callback (Native, W.Callbacks.Mouse_Scroll);
         Paths.Watch (Native, Win.Drops'Access, 33);
         Watching := True;
         W.Show (Native);
         Access_Session.Attach_Window (1, W.Native.Handle (Native));
         if Finder_Test then
            declare
               Requests : Glfw.Open_Requests.Path_Vectors.Vector;
            begin
               for Path of Files loop
                  Requests.Append (Ada.Directories.Full_Name (Path));
               end loop;
               if not Glfw.Open_Requests.Send_Through_Host (Requests) then
                  return False;
               end if;
            end;
         end if;
         GPU.Set_Readback_Enabled (Device, Smoke);
      end if;
      return True;
   end Open_Window;

   procedure Event_Loop is
   begin
      while not Done loop
         if not Headless and then W.Should_Close (Native) then
            W.Set_Should_Close (Native, False);
            Execute (Quit);
         end if;
         exit when (Smoke or else Headless) and then Clock >= Limit;
         Tick;
         if not Done then
            if Headless then
               delay 0.002;
            else
               GPU.Wait_For_Events (if Pending (App) > 0 then 0.008 else 0.05);
            end if;
         end if;
      end loop;
   end Event_Loop;

begin
   Start (App, Hostkit.Resources.Beside_Executable ("share/fonts/urw-base35"), Status);
   if Status /= Success or else Guikit.Text.Initialize
     (Font, Hostkit.Resources.Beside_Executable ("share/fonts/DejaVuSans.ttf"),
      Guikit.Text.Font_Path_Vectors.Empty_Vector) /= Text_Render_Success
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
      Event_Loop;
   end if;
   Cleanup;
   return (if Headless or else Smoke then Verified else Presented);
exception
   when others =>  --  AQ: audited exception boundary. Stop child tasks before propagating a frame failure.
      Cleanup;
      raise;
end Show;
