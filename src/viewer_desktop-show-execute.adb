separate (Viewer_Desktop.Show)
procedure Execute (Op : Command) is
   Tab : View renames Tabs (Current);
   R : Reading renames Tab.Reader;
   Info : constant Snapshot := Inspect (App, Tab.Id);
   procedure Cycle (Step : Integer) is
   begin
      for I in Tabs.all'Range loop
         declare
            Target : constant Positive := (Current - 1 + I * Step) mod Tabs.all'Length + 1;
         begin
            if Tabs (Target).Id /= 0 then
               Select_Tab (Target);
               exit;
            end if;
         end;
      end loop;
   end Cycle;
   procedure Change_Cover is
   begin
      Settings.Separate_Cover := not Settings.Separate_Cover;
      Settings_Dirty := Can_Write and then Settings.Writable;
      for T of Tabs.all loop
         if T.Id /= 0 and then T.Layout in Spread | Continuous_Spread then
            T.Page := Spread_Start (T.Page);
            T.X := 0.0;
            T.Y := 0.0;
            T.Pinned := False;
            Move_View (App, T.Id);
         end if;
      end loop;
      Message := To_Unbounded_String
        (Text ("toggle_cover") & "  " & Text (if Settings.Separate_Cover then "on_state" else "off_state"));
   end Change_Cover;

   procedure Change_Reload is
   begin
      Settings.Auto_Reload := not Settings.Auto_Reload;
      Settings_Dirty := Can_Write and then Settings.Writable;
      Message := To_Unbounded_String
        (Text ("toggle_reload") & "  " & Text (if Settings.Auto_Reload then "on_state" else "off_state"));
   end Change_Reload;

   --  Pages and thumbnails already converted are dropped and fetched again
   --  in the new colours, from the session cache where it still holds them.
   procedure Change_Dark is
   begin
      Settings.Dark_Pages := not Settings.Dark_Pages;
      Settings_Dirty := Can_Write and then Settings.Writable;
      for T of Tabs.all loop
         if T.Id /= 0 then
            Viewer_Images.Retire (Pictures, T.Id);
         end if;
      end loop;
      Thumbs := [others => <>];
      Message := To_Unbounded_String
        (Text ("toggle_dark") & "  " & Text (if Settings.Dark_Pages then "on_state" else "off_state"));
   end Change_Dark;

   --  Every open tab's signatures are checked again.
   procedure Check_All_Again is
   begin
      Settings_Dirty := Can_Write and then Settings.Writable;
      for S of Shells loop
         if S.Live then
            for V of S.Pages.all loop
               V.Signed_Document := 0;
            end loop;
         end if;
      end loop;
   end Check_All_Again;
   --  Every tab's signatures are checked again with or without the computer's authorities.
   procedure Change_System_Trust is
   begin
      Settings.System_Trust := not Settings.System_Trust;
      Check_All_Again;
      Message := To_Unbounded_String
        (Text ("toggle_system_trust") & "  " & Text (if Settings.System_Trust then "on_state" else "off_state"));
   end Change_System_Trust;
   --  Fetch revocation data whenever signatures are checked, or only on request; turning it on checks
   --  every open tab again.
   procedure Change_Auto_Revocation is
   begin
      Settings.Auto_Revocation := not Settings.Auto_Revocation;
      Check_All_Again;
      Message := To_Unbounded_String
        (Text ("toggle_auto_revocation") & "  " & Text (if Settings.Auto_Revocation then "on_state" else "off_state"));
   end Change_Auto_Revocation;

   --  Check this tab's signatures again, fetching revocation data online.
   procedure Check_Revocation is
      Status : Pdflib.Status;
   begin
      Verify (App, Tab.Id, Anchors, Status, Settings.System_Trust, Online => True);
      Message := To_Unbounded_String
        (Text (if Status = Success then "revocation_checking" else "revocation_busy"));
   end Check_Revocation;

   procedure Move_Match is
   begin
      R.Notice := Null_Unbounded_String;
      if Op = Next_Match and then R.Chosen < R.Hits.Last_Index then
         R.Chosen := R.Chosen + 1;
      elsif Op = Previous_Match and then R.Chosen > 1 then
         R.Chosen := R.Chosen - 1;
      elsif Op = Next_Match and then R.More then
         R.Hits.Clear;
         R.Chosen := 0;
         R.More := False;
         R.Partial := True;
         R.Scanning := True;
         return;
      elsif R.Complete then
         R.Chosen := (if Op = Next_Match then 1 else R.Hits.Last_Index);
         R.Notice := To_Unbounded_String (Text ("wrapped"));
      else
         R.Notice := To_Unbounded_String (Text (if R.Scanning then "searching" else "partial_text"));
         return;
      end if;
      R.Reveal := True;
   end Move_Match;

   procedure History_Move is
   begin
      declare
         procedure Restore (From, Into : in out History) is
         begin
            if From.Count > 0 then
               Push (Into, Here (Tab));
               declare
                  L : Location renames From.Items (From.Count);
               begin
                  Tab.Page := L.Page;
                  Tab.X := L.X;
                  Tab.Y := L.Y;
                  Tab.Factor := L.Factor;
                  Tab.Sizing := L.Sizing;
                  Tab.Layout := L.Layout;
                  Tab.Turn := L.Turn;
                  Tab.Pinned := False;
                  Tab.Failed := False;
                  From.Count := From.Count - 1;
                  Move_View (App, Tab.Id);
               end;
            end if;
         end Restore;
      begin
         if Op = Go_Back then
            Restore (Tab.Past, Tab.Future);
         else
            Restore (Tab.Future, Tab.Past);
         end if;
      end;
   end History_Move;

   procedure Step_Page is
   begin
      Push (Tab.Past, Here (Tab));
      Tab.Future.Count := 0;
      if Op = Next_Page then
         declare
            Step : constant Positive :=
              (if Tab.Layout in Spread | Continuous_Spread and then Paired (Tab.Page) then 2 else 1);
         begin
            if Tab.Page + Step <= Info.Pages then
               Tab.Page := Tab.Page + Step;
            end if;
         end;
      else
         Tab.Page := Integer'Max (1, Tab.Page - (if Tab.Layout in Spread | Continuous_Spread then 2 else 1));
      end if;
      Tab.Warnings := Diagnostics.No_Flags;
      Tab.X := 0.0;
      Tab.Y := 0.0;
   end Step_Page;

   procedure Zoom_Or_Rotate is
   begin
      if Tab.Mapping.Width > 0 then
         Tab.Target := (Long_Float (Win.X) * Scale, Long_Float (Win.Y) * Scale);
         if Win.Y < 76 then
            Tab.Target := (Long_Float (Width) / 2.0, Long_Float (Height) / 2.0);
         end if;
         Tab.Anchor_Point := Inverse (Tab.Mapping, Tab.Target);
         Tab.Pinned := True;
      end if;
      if Op in Smaller | Larger then
         Tab.Sizing := Free;
         Tab.Factor := Long_Float'Max (Zoom'First, Long_Float'Min
           (Zoom'Last, Tab.Factor * (if Op = Larger then 1.2 else 1.0 / 1.2)));
      else
         Tab.Turn := (Tab.Turn + (if Op = Rotate_Left then 270 else 90)) mod 360;
      end if;
   end Zoom_Or_Rotate;

   procedure Fit_Or_Switch is
   begin
      if Op = Switch_Mode then
         Tab.Layout := (if Tab.Layout = Mode'Last then Single else Mode'Succ (Tab.Layout));
         if Tab.Layout in Spread | Continuous_Spread then
            Tab.Page := Spread_Start (Tab.Page);
         end if;
      end if;
      Tab.Sizing := (if Op = Fit_Width then Across else Whole);
      Tab.X := 0.0;
      Tab.Y := 0.0;
   end Fit_Or_Switch;

   procedure Change_View is
   begin
      if not Allowed (App, Tab.Id, Read_Page) then
         return;
      end if;
      Tab.Pinned := False;
      case Op is
         when Previous_Page | Next_Page =>
            Step_Page;
         when Smaller | Larger | Rotate_Left | Rotate_Right =>
            Zoom_Or_Rotate;
         when Fit_Page | Fit_Width | Switch_Mode =>
            Fit_Or_Switch;
         when others => raise Program_Error;
      end case;
      Tab.Failed := False;
      Move_View (App, Tab.Id);
   end Change_View;

   --  The settings open in a window of their own on their first section, as Files' do; when that window is open
   --  already it comes to the front as it is.
   procedure Open_Settings is
   begin
      Palette := False;
      Message := Null_Unbounded_String;
      if not (for some S of Shells => S.Live and then not S.Doomed and then S.Settings_Only) then
         Guikit.Settings_Panel.Reset (Settings_Form);
         Refresh_Settings;
         Guikit.Settings_Panel.Set_Active_Section (Settings_Form, 1);
      end if;
      Open_Settings_Window;
   end Open_Settings;

   --  Every setting the panel shows goes back to its default; a switch goes as its command turns it, so what
   --  depends on it follows.
   procedure Reset_Preferences is
      Default : constant Config.Config := (others => <>);
   begin
      if Settings.Separate_Cover /= Default.Separate_Cover then
         Change_Cover;
      end if;
      if Settings.Auto_Reload /= Default.Auto_Reload then
         Change_Reload;
      end if;
      if Settings.Dark_Pages /= Default.Dark_Pages then
         Change_Dark;
      end if;
      if Settings.System_Trust /= Default.System_Trust then
         Change_System_Trust;
      end if;
      if Settings.Auto_Revocation /= Default.Auto_Revocation then
         Change_Auto_Revocation;
      end if;
      Settings.Theme := Default.Theme;
      Settings.Locale := Default.Locale;
      Language;
      Settings.Mode := Default.Mode;
      Settings.Restore_Session := Default.Restore_Session;
      Settings.Advance_Seconds := Default.Advance_Seconds;
      Settings.Image_DPI := Default.Image_DPI;
      Settings.Archival_Level := Default.Archival_Level;
      Settings.Source_Editor := Default.Source_Editor;
      Settings.Pen_Color := Default.Pen_Color;
      Settings.Pen_Width := Default.Pen_Width;
      Pen.Color := Settings.Pen_Color;
      Pen.Width := Settings.Pen_Width;
      Settings_Dirty := Can_Write and then Settings.Writable;
      Message := To_Unbounded_String (Text ("settings_reset_done"));
      if Dialog = Settings_Pane then
         Refresh_Settings;
      end if;
   end Reset_Preferences;

   procedure Preferences is
   begin
      case Op is
         when Change_Theme =>
            Settings.Theme := (if Settings.Theme = Theme_Kind'Last then Theme_Kind'First
                               else Theme_Kind'Succ (Settings.Theme));
            Message := To_Unbounded_String (Text (Ada.Characters.Handling.To_Lower (Settings.Theme'Image)));
            Settings_Dirty := Can_Write and then Settings.Writable;
         when Change_Language =>
            Settings.Locale := (if Settings.Locale = Config.Language'Last then Config.Language'First
                                else Config.Language'Succ (Settings.Locale));
            Language;
            Message := To_Unbounded_String (Text (Ada.Characters.Handling.To_Lower (Settings.Locale'Image)));
            Settings_Dirty := Can_Write and then Settings.Writable;
         when Shortcuts =>
            Mark_Index := 1;
            Edit_Keys := Settings.Bindings;
            Dialog := Bind_Keys;
         when Show_Settings =>
            Open_Settings;
         when Reset_Settings =>
            Reset_Preferences;
         when others => raise Program_Error;
      end case;
   end Preferences;

   --  Choose a drawing tool, or put it down when it is chosen again.
   --  Change the pen's colour or width and remember it with the preferences.
   procedure Pen_Command is
   begin
      Pen.Color := (if Op = Pen_Color then (Pen.Color + 1) mod 6 else Pen.Color);
      Pen.Width := (if Op = Pen_Width then Viewer_Drawings.Next_Width (Pen.Width) else Pen.Width);
      Settings.Pen_Color := Pen.Color;
      Settings.Pen_Width := Pen.Width;
      Settings_Dirty := Can_Write and then Settings.Writable;
      Message := To_Unbounded_String (Text ("pen_style") & " " & Color_Name (Pen.Color) & ","
                                      & Pen.Width'Image & " pt");
   end Pen_Command;

   --  The kind of drawing a drawing command makes; ink for the adjusting tool.
   function Tool_Of (Op : Command) return Local.Drawing_Kind is
     (case Op is when Draw_Rectangle => Local.Rectangle, when Draw_Ellipse => Local.Ellipse,
                 when Add_Text_Box => Local.Text_Box, when Draw_Line => Local.Line, when Draw_Arrow => Local.Arrow,
                 when Draw_Highlighter => Local.Highlighter, when Draw_Polygon => Local.Polygon,
                 when Add_Stamp => Local.Stamp, when others => Local.Ink);

   procedure Draw_Command is
      Tool : constant Local.Drawing_Kind := Tool_Of (Op);
   begin
      if Op in Pen_Color | Pen_Width then
         Pen_Command;
         return;
      end if;
      Pen := (Active => not Pen.Active or else Pen.Tool /= Tool or else Pen.Adjusting /= (Op = Adjust_Drawings),
              Adjusting => Op = Adjust_Drawings, Tool => Tool, Color => Pen.Color, Width => Pen.Width,
              Stamp_Text => Pen.Stamp_Text, others => <>);
      Win.Pen := Pen.Active;
      Message := To_Unbounded_String
        (Text (if not Pen.Active then "draw_off" elsif Pen.Adjusting then "adjust_hint"
               else "draw_hint_" & Ada.Characters.Handling.To_Lower (Tool'Image)));
   end Draw_Command;

   --  Undo or redo the last change to the current tab's marks.
   procedure History_Command is
      S : Record_State renames States (Tabs (Current).Slot);
   begin
      Pen.Chosen := 0;
      if (if Op = Undo_Mark then Local.Undo (S.Data) else Local.Redo (S.Data)) then
         S.Due := Time_First;
         Message := To_Unbounded_String (Text (if Op = Undo_Mark then "undone" else "redone"));
      end if;
   end History_Command;

   --  Switch measuring or a presentation on or off.
   procedure Tool_Command is
   begin
      if Op = Split_View then
         Split_Command;
      elsif Op in Draw_Ink .. Pen_Width then
         Draw_Command;
      elsif Op in Undo_Mark | Redo_Mark then
         History_Command;
      elsif Op = Copy_Region then
         Snapping := not Snapping;
         Snap_Points := 0;
         Message := To_Unbounded_String (Text (if Snapping then "copy_region_hint" else "copy_region_off"));
      elsif Op = Reflow_View then
         --  A tab's own view: its page's text in headings, paragraphs and tables, wrapped to the window.
         Tabs (Current).Reflowing := not Tabs (Current).Reflowing;
         Tabs (Current).Reflow_Page := 0;
         Tabs (Current).Reflow_Ready := False;
         Message := To_Unbounded_String (Text (if Tabs (Current).Reflowing then "reflow_on" else "reflow_off"));
      elsif Op = Read_Aloud then
         --  Reading aloud is one voice: started in another window, it moves here.
         Reading_Aloud := not Reading_Aloud or else Speech_Window /= This;
         Speech_Window := This;
         Spoken_Sent := 0;
         if not Headless then
            Viewer_Speech.Stop;
         end if;
         Message := To_Unbounded_String (Text (if Reading_Aloud then "read_aloud_on" else "read_aloud_off"));
      elsif Op = Magnify then
         Win.Track := not Win.Track;
         Message := To_Unbounded_String (Text (if Win.Track then "magnify_on" else "magnify_off"));
      elsif Op = Measure then
         Measuring := not Measuring;
         Cropping := False;
         Redacting := False;
         Placing := False;
         Linking := False;
         Signing := False;
         Measure_Points := 0;
         Message := To_Unbounded_String (Text (if Measuring then "measure_hint" else "measure_off"));
      elsif Presenting then
         Stop_Presentation;
      else
         Start_Presentation;
      end if;
   end Tool_Command;

   --  Find the printers on the writer task; the print dialog opens when they are known.
   --  Or ask for the path of the other version to compare with.
   procedure Start_Output (Op : Command) is
   begin
      if Op in Play_Media .. Stop_Media then
         Media_Command (Op);
         return;
      elsif Op = Compare_Documents then
         Intent := Compare_Documents;
         Pending_Other := Null_Unbounded_String;
         Field := Wide.Null_Unbounded_Wide_Wide_String;
         Caret := 0;
         Origin := 0;
         Dialog := Pick_Input;
         return;
      end if;
      Pending_Write := (Kind => List_Printers, Slot => Tab.Slot, others => <>);
      Queued := True;
      Message := To_Unbounded_String (Text ("printers_finding"));
   end Start_Output;

   --  The commands that change how signatures are checked.
   procedure Signature_Option is
   begin
      if Op = Toggle_System_Trust then
         Change_System_Trust;
      elsif Op = Check_Online then
         Check_Revocation;
      else
         Change_Auto_Revocation;
      end if;
   end Signature_Option;

   --  The page overview opens with the current page chosen and its row near the top, or closes when open.
   procedure Toggle_Overview is
      T : View renames Tabs (Current);
   begin
      if Dialog = Page_Grid then
         Dialog := Reading_Page;
         return;
      end if;
      T.Grid_Pick := Place_Of (T, T.Page, Inspect (App, T.Id).Pages);
      T.Grid_Top := Natural'Max (0, (T.Grid_Pick - 1) / Grid_Columns - 1);
      Palette := False;
      Dialog := Page_Grid;
   end Toggle_Overview;

   --  The command menu or the page overview opens, or closes when open.
   procedure Toggle_View is
   begin
      if Op = Menu then
         Palette := not Palette;
         Guikit.Command_Palette.Reset (Command_List);
         Command_Rows.Clear;
         Guikit.Command_Palette.Select_First (Command_List);
      else
         Toggle_Overview;
      end if;
   end Toggle_View;

   procedure View_Options is
   begin
      case Op is
         when Show_Results => Set_Section (Results);
         when Show_Outline => Set_Section (Contents);
         when Show_Annotations => Set_Section (Annotations);
         when Show_Local => Set_Section (Marks);
         when Show_Thumbnails => Set_Section (Thumbnails);
         when Actual_Size => Set_Zoom (1.0);
         when Toggle_Cover =>
            Change_Cover;
         when Toggle_Reload =>
            Change_Reload;
         when Toggle_Dark =>
            Change_Dark;
         when Toggle_System_Trust | Check_Online | Toggle_Auto_Revocation =>
            Signature_Option;
         when Print_Document | Compare_Documents | Play_Media .. Stop_Media => Start_Output (Op);
         when Go_To | Zoom_Percent =>
            Entering := True;
            Zooming := Op = Zoom_Percent;
            Field := Wide.Null_Unbounded_Wide_Wide_String;
            Caret := 0;
            Origin := 0;
         when others => Change_View;
      end case;
   end View_Options;

   procedure Text_Command is
   begin
      case Op is
         when Find_Text =>
            Caret := 0;
            Origin := 0;
            Searching := True;
            Draft := R.Query;
            Draft.Query := Wide.Null_Unbounded_Wide_Wide_String;
         when Next_Match | Previous_Match =>
            Move_Match;
         when Select_Page =>
            Select_Text ((Page => Tab.Page, others => <>), (Page => Tab.Page, Position => 0, others => <>));
         when Copy_Selection =>
            if not Headless then
               W.Clipboard.Set (Native, To_String (R.Selection.Content));
               Message := To_Unbounded_String (Text ("copied"));
            end if;
         when others => raise Program_Error;
      end case;
   end Text_Command;

   procedure Request_Quit is
   begin
      if Persistent then
         Exiting := True;
         if Can_Write and then Settings.Writable then
            Settings.Width := Integer'Max (320, Integer'Min (16384, Window_Width));
            Settings.Height := Integer'Max (240, Integer'Min (16384, Window_Height));
            Settings.Mode := Mode'Pos (Tab.Layout);
            Keep_Session;
            Settings_Dirty := True;
         end if;
      else
         Done := True;
      end if;
   end Request_Quit;

   procedure Close_Current is
   begin
      if Persistent and then not Discarding then
         Closing := True;
         Closing_Window := This;
         return;
      end if;
      Clear (Entry_Text);
      Forget (Tab);
      Close (App, Tab.Id);
      Tab := (others => <>);
      Cycle (1);
   end Close_Current;

   --  Open, close and move windows, and move tabs within a window.
   procedure Windows_Command is
      Made : Natural;
   begin
      case Op is
         when New_Window => Windowing.New_Window (Made);
         when Move_To_Window => Move_Tab;
         when Close_Window => Windowing.Close_Window;
         when Move_Tab_Left => Place_Tab (Current, Integer'Max (0, Tab_Place (Current) - 1));
         when others => Place_Tab (Current, Tab_Place (Current) + 1);
      end case;
   end Windows_Command;

   procedure Window_Command is
   begin
      case Op is
         when Full_Screen =>
            if not Headless then
               if W.Full_Screen.Is_Full_Screen (Native) then
                  W.Full_Screen.Leave (Native, Win.Saved);
               else
                  W.Full_Screen.Enter (Native, Win.Saved);
               end if;
            end if;
         when Focus => Focused := not Focused;
         when Switch_Pane => Select_Tab (if Current = Left_Tab then Right_Tab else Left_Tab);
         when Toggle_Sidebar => Sidebar := not Sidebar;
         when Next_Tab => Cycle (1);
         when Previous_Tab => Cycle (-1);
         when Close_Tab =>
            Close_Current;
         when Reload =>
            Viewer_Sessions.Reload (App, Tab.Id, not Info.Repair_Mode, Status);
         when New_Window .. Move_Tab_Right => Windows_Command;
         when others => raise Program_Error;
      end case;
   end Window_Command;
begin
   Win.Dirty := True;
   if not Enabled (Op) then
      return;
   end if;
   case Op is
      when Menu | Show_Overview => Toggle_View;
      when Change_Theme | Change_Language | Shortcuts | Show_Settings | Reset_Settings => Preferences;
      when Find_Text .. Copy_Selection => Text_Command;
      when Show_Info => Information := not Information;
      when Go_Back | Go_Forward => History_Move;
      when Choose =>
         Folder.Nav.Back.Clear;
         Folder.Nav.Forward.Clear;
         Browse (if Length (Folder.Folder) > 0 then To_String (Folder.Folder) else ".");
      when Quit =>
         Request_Quit;
      when Bookmark_Page .. Import_Comments => Mark_Action (Op);
      when Full_Screen .. Move_Tab_Right | Toggle_Sidebar => Window_Command;
      when Measure | Present | Magnify | Read_Aloud | Reflow_View | Copy_Region | Split_View | Draw_Ink .. Redo_Mark =>
         Tool_Command;
      when others => View_Options;
   end case;
end Execute;
