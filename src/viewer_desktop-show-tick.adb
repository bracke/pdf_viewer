with CryptoLib.Secure_Wipe;
separate (Viewer_Desktop.Show)
procedure Tick is
   Before : constant Natural := Pending (App);
   use type GPU.Image_Status;
   function Editing_Field return Boolean is (Searching or else Entering or else Palette);
   --  A click in the other pane of a split view makes its tab the current one.
   procedure Focus_Pane (E : Event) is
      Column : constant Integer := Integer (Long_Float (E.X) * Scale);
      Right : constant Boolean := (if RTL then Width - Column - 1 else Column) >= Split_Column;
   begin
      if Split and then E.Click and then Dialog = Reading_Page and then Right /= (Current = Right_Tab)
        and then Integer (Long_Float (E.Y) * Scale) >= (if Focused then 0 else 76)
      then
         Select_Tab (if Right then Right_Tab else Left_Tab);
      end if;
   end Focus_Pane;

   procedure Drain_Opens is
   begin
      if Dialog /= Reading_Page or else Editing_Field
        or else Choosing or else Length (Address) > 0 or else Queued or else Writing_Action
        or else Closing or else Exiting or else Inspect (App, Tabs (Current).Id).Password /= None
      then
         return;
      end if;
      for Path of Win.Drops.Pending loop
         Add (Path);
      end loop;
      Win.Drops.Pending.Clear;
      if not Headless and then This = Focus_Window then
         for Path of Glfw.Open_Requests.Take (33) loop
            Add (Path);
         end loop;
      end if;
   end Drain_Opens;
   procedure Collect_Input is
      --  The chooser's history and sort, which the listing read for it does not know.
      Kept : constant Viewer_Chooser.Navigation := Folder.Nav;
   begin
      if Browsing and then Browser_Window = This then
         select
            Browser.Collect (Folder);
            Browsing := False;
            Browser_Window := 0;
            Folder.Nav := Kept;
            Viewer_Chooser.Sort (Folder);
            Folder.Selected := Integer'Min (1, Folder.Names.Last_Index);
            Win.Dirty := True;
         else
            null;
         end select;
      end if;
      for I in 1 .. Win.Count loop
         Access_Focus := 0;
         Focus_Pane (Win.Input (I));
         if not Carry_Tab (Win.Input (I)) and then not Carry_Thumb (Win.Input (I)) then
            Handle (Win.Input (I));
         end if;
         CryptoLib.Secure_Wipe.Wipe (Win.Input (I).Char'Address, Wide_Wide_Character'Size / 8);
         Win.Input (I) := (others => <>);
      end loop;
      Win.Count := 0;
      if Win.Overflow then
         Win.Overflow := False;
         Clear (Entry_Text);
         Message := To_Unbounded_String (Text ("limit"));
      end if;
   end Collect_Input;

   --  Reopen a changed file once it has been left alone briefly. A writer
   --  may still be busy, so a failed reopen is retried a few times, each
   --  after a longer wait. A password is never retained, so an encrypted
   --  file waits for the user instead.
   procedure Reload_Changed (Tab : in out View; Info : Snapshot) is
      Status : Pdflib.Status;
   begin
      if Settings.Auto_Reload and then not Info.Busy and then Info.Password = None
        and then Tab.Reload_Tries < 5 and then Clock >= Tab.Reload_At
      then
         Tab.Reload_Tries := Tab.Reload_Tries + 1;
         Tab.Reload_At := Clock + Milliseconds (500 * 2 ** Tab.Reload_Tries);
         Viewer_Sessions.Reload (App, Tab.Id, Info.Repair_Mode, Status);
         Win.Dirty := True;
      end if;
   end Reload_Changed;

   --  Show a tab's new document. A changed file keeps the reader's page
   --  until its reopened version replaces it.
   procedure New_Generation (Tab : in out View; Info : Snapshot) is
   begin
      if Info.Changed then
         Tab.Keep_Page := Natural'Max (Tab.Keep_Page, Tab.Page);
         Tab.Reload_Tries := 0;
         Tab.Reload_At := Clock + Milliseconds (500);
      end if;
      Forget (Tab);
      Address := Null_Unbounded_String;
      Tab.Generation := Info.Version.Document;
      Tab.Page := 1;
      if not Info.Changed and then Tab.Keep_Page > 0 and then Info.Pages > 0 then
         Tab.Page := Positive'Min (Tab.Keep_Page, Info.Pages);
         Tab.Keep_Page := 0;
         Tab.Reload_Tries := 0;
         Message := To_Unbounded_String (Text ("reloaded"));
      end if;
      Tab.Failed := False;
      Win.Dirty := True;
   end New_Generation;

   --  Turn the page of a presentation that advances by itself, and stop at
   --  the last page.
   procedure Advance_Presentation is
   begin
      if Presenting and then Advancing and then Clock >= Next_Advance then
         if Tabs (Current).Page < Inspect (App, Tabs (Current).Id).Pages then
            Execute (Next_Page);
            Next_Advance := Clock + Seconds (Settings.Advance_Seconds);
         else
            Advancing := False;
         end if;
      end if;
   end Advance_Presentation;

   --  Show the forward-search target once the first document and its
   --  SyncTeX file are read.
   procedure Advance_Forward is
      use type Viewer_SyncTeX.Loader.State;
   begin
      if Forward_Line = 0 or else This /= 1 or else Tabs (First_Tab).Id = 0
        or else Inspect (App, Tabs (First_Tab).Id).Pages = 0
      then
         return;
      end if;
      declare
         Path : constant String := To_String (Tabs (First_Tab).Source);
         Status : constant Viewer_SyncTeX.Loader.State := Viewer_SyncTeX.Loader.Request (Path);
         Place : Viewer_SyncTeX.Location;
      begin
         if Status = Viewer_SyncTeX.Loader.Loading then
            return;
         end if;
         Place := Viewer_SyncTeX.Loader.Forward (Path, To_String (Forward_File), Forward_Line);
         Forward_Line := 0;
         if Place.Page in 1 .. Inspect (App, Tabs (First_Tab).Id).Pages then
            Select_Tab (First_Tab);
            declare
               Target : Navigation.Destination := (Valid => True, Page => Place.Page, Mode => Navigation.XYZ,
                                                   others => <>);
            begin
               for D of Known loop
                  if D.Id = Tabs (First_Tab).Id and then D.Page.Index = Place.Page then
                     Target.Has_Point := True;
                     Target.Point := (0.0, Long_Float'Min (D.Page.Height, D.Page.Height - Place.Y + 24.0));
                  end if;
               end loop;
               Jump (Place.Page, (if Target.Has_Point then Target else (others => <>)));
            end;
         else
            Message := To_Unbounded_String
              (Text (if Status = Viewer_SyncTeX.Loader.Ready then "synctex_none"
                     elsif Status = Viewer_SyncTeX.Loader.Absent then "synctex_absent" else "synctex_failed"));
         end if;
      end;
   end Advance_Forward;

   --  Ask for the layout of the page the reflow view shows, once for each page.
   procedure Advance_Reflow is
      T : View renames Tabs (Current);
   begin
      if T.Reflowing and then T.Id /= 0 and then T.Reflow_Page /= T.Page and then Inspect (App, T.Id).Pages > 0 then
         Request_Text (App, T.Id, (Kind => VT.Reflow, First => (Page => T.Page, others => <>),
                       Last => (Page => T.Page, others => <>), others => <>), Status);
         T.Reflow_Page := T.Page;
         T.Reflow_Ready := False;
         T.Reflow_Top := 0;
         if Status /= Success then
            T.Reflowing := False;
            Message := To_Unbounded_String (Text ("reflow_blocked"));
         end if;
      end if;
   end Advance_Reflow;

   --  Ask for the text of the page being read aloud and speak it once it is in.
   procedure Advance_Speech is
      T : View renames Tabs (Current);
   begin
      if not Reading_Aloud or else Speech_Window /= This or else T.Id = 0 or else Inspect (App, T.Id).Pages = 0 then
         return;
      elsif not Allowed (App, T.Id, Accessible_Text) then
         Reading_Aloud := False;
         Message := To_Unbounded_String (Text ("read_aloud_blocked"));
      elsif T.Spoken_Page /= T.Page then
         Request_Text (App, T.Id, (Kind => VT.Read_Aloud, First => (Page => T.Page, others => <>),
                       Last => (Page => T.Page, Position => 0, others => <>), others => <>), Status);
         if Status = Success then
            T.Spoken_Page := T.Page;
            T.Spoken := To_Unbounded_String (Text ("loading"));
         end if;
      elsif Spoken_Sent /= T.Page and then T.Spoken /= To_Unbounded_String (Text ("loading")) then
         if not Headless and then Spoken_Sent /= 0 then
            Viewer_Speech.Stop;
         end if;
         Spoken_Sent := T.Page;
         if not Headless and then not Viewer_Speech.Speak (To_String (T.Spoken)) then
            Reading_Aloud := False;
            Message := To_Unbounded_String (Text ("read_aloud_unavailable"));
         else
            Message := To_Unbounded_String (Text ("read_aloud_page") & T.Page'Image);
         end if;
      end if;
   end Advance_Speech;

   --  Redraw every window when the playing media shows a new frame or changes what it does,
   --  and say when it ends, fails or reaches no sound program.
   procedure Follow_Media is
      Now : constant Natural := Viewer_Players.Serial (Player);
      State : constant Viewer_Players.Phase := Viewer_Players.State (Player);
   begin
      if Play_Slot = 0 or else Now = Play_Seen then
         return;
      end if;
      Play_Seen := Now;
      for S of Shells loop
         if S.Live then
            S.Shell.Dirty := True;
         end if;
      end loop;
      if State = Viewer_Players.Ended then
         Message := To_Unbounded_String (Text ("media_ended"));
      elsif State = Viewer_Players.Failed then
         Message := To_Unbounded_String (Text ("media_failed"));
      elsif State = Viewer_Players.Paused then
         Message := To_Unbounded_String (Text ("media_paused"));
      elsif not Viewer_Players.Sound_Heard (Player) then
         Message := To_Unbounded_String (Text ("media_silent"));
      end if;
   end Follow_Media;

   --  Say how the last copied region went.
   procedure Report_Copy is
   begin
      if Copy_Window not in 0 | This then
         return;
      end if;
      case Viewer_Snapshots.Poll is
         when Viewer_Snapshots.Copied => Message := To_Unbounded_String (Text ("copy_region_done"));
         when Viewer_Snapshots.Failed => Message := To_Unbounded_String (Text ("copy_region_failed"));
         when Viewer_Snapshots.Unsupported => Message := To_Unbounded_String (Text ("copy_region_unsupported"));
         when Viewer_Snapshots.Idle | Viewer_Snapshots.Busy => return;
      end case;
      Win.Dirty := True;
   end Report_Copy;

   procedure Refresh_Tabs is
   begin
      for I in Tabs.all'Range loop
         if Tabs (I).Id /= 0 then
            declare
               Tab : View renames Tabs (I);
               Info : constant Snapshot := Inspect (App, Tab.Id);
            begin
               if Info.Version.Id = 0 then
                  Tab := (others => <>);
                  if Current = I then
                     for J in Tabs.all'Range loop
                        if Tabs (J).Id = Selected (App) then
                           Select_Tab (J);
                           exit;
                        end if;
                     end loop;
                  end if;
               elsif Info.Version.Document /= Tab.Generation then
                  New_Generation (Tab, Info);
               elsif Info.Changed then
                  Reload_Changed (Tab, Info);
               elsif Info.Pages > 0 and then Info.Result not in Success | Incomplete_Rendering | Password_Required
                 and then Pending (App) = 0 and then Waiting
               then
                  Tab.Failed := True;
               end if;
            end;
         end if;
      end loop;
   end Refresh_Tabs;

   procedure Replay (Send : Input) is
   begin
      declare
         Mods : constant K.Modifiers := (Send.Shift, Send.Primary, Send.Alt, Send.Primary);
      begin
         case Send.Pointer is
            when Idle =>
               if Send.Character_Input /= Wide_Wide_Character'Val (0) then
                  Character_Entered (Win, Send.Character_Input);
               else
                  Key_Changed (Win, Send.Key, 0, K.Press, Mods);
               end if;
            when Down | Move | Up =>
               Mouse_Position_Changed (Win, Mouse.Coordinate (Send.X),
                                       Mouse.Coordinate (Send.Y));
               if Send.Pointer /= Move then
                  Mouse_Button_Changed (Win, Mouse.Left_Button,
                    (if Send.Pointer = Down then Glfw.Input.Pressed else Glfw.Input.Released), Mods);
               end if;
               Refresh (Win);
            when Wheel =>
               Mouse_Scrolled (Win, Mouse.Scroll_Offset (Send.X),
                               Mouse.Scroll_Offset (Send.Y));
         end case;
      end;
   end Replay;

   procedure Present is
      Was_Failed : constant Boolean := Bridge_Failed;
      Batch : constant GPU.Submission_Batch := Frame;
      Ready : constant Boolean := Pending (App) = 0 and then not Waiting;
      procedure Submit_Window is
      begin
         GPU.Ensure_Ready (Device.all, Native, Width, Height);
         declare
            Outcome : constant GPU.Vulkan_Status := GPU.Present_Frame (Device.all, Batch, Width, Height);
         begin
            Presented := Outcome = GPU.Vulkan_Presented;
            Address_Shown := Presented and then Length (Address) > 0 and then Can_Launch;
            if Outcome = GPU.Vulkan_Present_Skipped then
               Win.Dirty := True;
            elsif not Presented then
               Done := True;
            elsif Smoke and then Ready then
               GPU.Settle_Readback (Device.all);
               Verified := Has_Page and then GPU.Readback_Region_Has_Ink
                 (Device.all, 0, 76, Width, Integer'Max (1, Height - 112));
               Done := True;
            end if;
         end;
      end Submit_Window;

      --  Act on what an inspection sends, in the current window.
      procedure Answer (Send : Input) is
      begin
         if Send.Stop then
            Verified := True;
            Execute (Quit);
         elsif Length (Send.Drop_Path) /= 0 then
            Win.Drops.Receive (Paths.Path_Vectors.Vector'[To_String (Send.Drop_Path)]);
            Win.Dirty := True;
         elsif Send.Focus_Node > 0 then
            Dispatch (Send.Focus_Node, A11y.Hosts.Focus_Request);
         elsif Send.Activate > 0 then
            Dispatch (Send.Activate, A11y.Hosts.Activate_Request);
         elsif Send.Select_Node > 0 then
            Dispatch (Send.Select_Node, A11y.Hosts.Select_Request);
         else
            Replay (Send);
         end if;
      end Answer;

      procedure Inspect_Frame is
         Ink : Boolean := False;
         Send : Input;
         Back : constant Positive := This;
      begin
         if Smoke then
            if GPU.Present_Frame (Device.all, Batch, Width, Height) /= GPU.Vulkan_Presented then
               Done := True;
               return;
            end if;
            GPU.Settle_Readback (Device.all);
            Ink := GPU.Readback_Region_Has_Ink (Device.all, 0, 76, Width, Height - 112);
         end if;
         if Observe /= null then
            if Observe_Windows /= null then
               Observe_Windows (Open_Count, Focus_Window);
            end if;
            Observe (Inspect (App, Tabs (Current).Id), Tabs (Current).Page, Batch.Icon_Quad_Count, Ink, Send);
            --  Input for another window gives it the keyboard and goes to it.
            if Send.Window in Shells'Range and then Send.Window /= This and then Shells (Send.Window).Live
              and then not Shells (Send.Window).Doomed
            then
               Focus_Window := Send.Window;
               Clear (Entry_Text);
               Shells (Send.Window).Shell.Dirty := True;
               Switch_To (Send.Window);
               Answer (Send);
               Switch_To (Back);
            else
               Answer (Send);
            end if;
         else
            Verified := Batch.Glyph_Vertex_Count > 0 and then
              (Files.Is_Empty or else (Has_Page and then Batch.Icon_Quad_Count > 0))
              and then (not Smoke or else Ink);
            Done := True;
         end if;
      end Inspect_Frame;
   begin
      Win.Dirty := Was_Failed /= Bridge_Failed or else (Waiting and then Pending (App) = 0);
      if Batch.Images in GPU.Invalid_Image | GPU.Image_Budget_Exceeded then
         Message := To_Unbounded_String (Text ("limit"));
         Done := True;
      elsif Headless then
         if This = Focus_Window and then Ready and then not Browsing and then not Writer_Busy and then not Queued then
            Inspect_Frame;
         end if;
      else
         Submit_Window;
      end if;
   end Present;
begin
   if not Headless then
      declare
         FW, FH, X, Y : Glfw.Size;
      begin
         Win.Get_Size (X, Y);
         W.Get_Framebuffer_Size (Native, FW, FH);
         if FW = 0 or else FH = 0 or else X = 0 then
            return;
         end if;
         if Width /= Natural (FW) or else Height /= Natural (FH) then
            Address_Shown := False;
            Width := Positive (FW);
            Height := Positive (FH);
            Win.Dirty := True;
            Move_View (App, Tabs (Current).Id);
         end if;
         Window_Width := Positive (X);
         Window_Height := Integer'Max (1, Integer (Y));
         Scale := Long_Float'Max (Density'First, Long_Float'Min (Density'Last, Long_Float (FW) / Long_Float (X)));
      end;
   end if;
   Collect_Input;
   Drain_Opens;
   --  Each result goes to the window that shows its document.
   Poll_Results;
   --  Every window may be waiting for the work to settle.
   if Pending (App) /= Before then
      for S of Shells loop
         if S.Live then
            S.Shell.Dirty := True;
         end if;
      end loop;
   end if;
   Refresh_Tabs;
   Advance_Presentation;
   Advance_Forward;
   Advance_Speech;
   Advance_Reflow;
   Follow_Media;
   Report_Copy;
   Advance_Search;
   Service_Accessibility;
   Synchronize;
   if Done then
      return;
   end if;
   if Win.Dirty then
      Present;
   end if;
end Tick;
