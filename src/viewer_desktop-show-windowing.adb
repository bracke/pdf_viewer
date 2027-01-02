with Ada.Unchecked_Deallocation;
with Glfw.Windows.Focusing;
separate (Viewer_Desktop.Show)
package body Windowing is
   --  What a window that is not current keeps of its state: the variables
   --  of the same names hold the current window's.
   type Window_Rest is record
      Tree : Accessibility_Node_Vectors.Vector;
      Width : Positive := 1024;
      Height : Positive := 768;
      Window_Width : Positive := 1024;
      Window_Height : Positive := 768;
      Scale : Density := 1.0;
      Current : Positive := 1;
      Actions : Binding_Array;
      Access_Focus : Natural := 0;
      Published_Tab : Session_Id := 0;
      Bridge_Failed : Boolean := False;
      Filling : Viewer_Details.Row;
      Dialog : Dialog_Kind := Reading_Page;
      Interrupted : Dialog_Kind := Reading_Page;
      Intent : Command := Bookmark_Page;
      Mark_Index : Positive := 1;
      Finding : Boolean := False;
      Pen : Viewer_Drawings.Draft;
      Saved_Extension : Unbounded_String;
      Editing : Natural := 0;
      Message : Unbounded_String;
      Caret : Natural := 0;
      Origin : Natural := 0;
      Field : Wide.Unbounded_Wide_Wide_String;
      Controls : Buttons;
      Count : Natural := 0;
      Sidebar : Boolean := False;
      Focused : Boolean := False;
      Choosing : Boolean := False;
      Browsing : Boolean := False;
      Presenting : Boolean := False;
      Presented_Full_Screen : Boolean := False;
      Advancing : Boolean := False;
      Presented_Layout : Mode := Single;
      Presented_Sizing : Fit_Mode := Whole;
      Presented_Factor : Zoom := 1.0;
      Next_Advance : Time := Time_First;
      Measuring : Boolean := False;
      Measure_Points : Natural := 0;
      Measure_Page : Natural := 0;
      Measure_From : Geometry.Point := (0.0, 0.0);
      Cropping, Redacting, Placing, Linking, Signing : Boolean := False;
      Area_For : Area_Use := For_Link;
      Crop_Points, Crop_Page : Natural := 0;
      Crop_From : Geometry.Point := (0.0, 0.0);
      Place_Page : Positive := 1;
      Place_Every : Boolean := False;
      Place_Box : Geometry.Rectangle := ((0.0, 0.0), (0.0, 0.0));
      Place_Opacity : Viewer_Picture_Preview.Percent := 100;
      Measure_To : Geometry.Point := (0.0, 0.0);
      Snapping : Boolean := False;
      Snap_Points : Natural := 0;
      Snap_X : Integer := 0;
      Snap_Y : Integer := 0;
      Snap_Region : Image_Rectangle;
      Split : Boolean := False;
      Left_Tab : Positive := 1;
      Right_Tab : Positive := 1;
      Split_Column : Natural := 0;
      Palette : Boolean := False;
      Entering : Boolean := False;
      Zooming : Boolean := False;
      Information : Boolean := False;
      Searching : Boolean := False;
      Drag_Text : Boolean := False;
      Draft : VT.Request;
      Drag_Start : VT.Caret;
      Visible : Visible_Pages;
      Visible_Count : Natural := 0;
      Lens_Pages : Lens_Array;
      Lens_Count : Natural := 0;
      Command_List : Guikit.Command_Palette.Palette;
      Panel_Mode : Section := Thumbnails;
      Address : Unbounded_String;
      Address_Shown : Boolean := False;
      Thumbs : Thumb_Array;
      Side_Width : Integer range 150 .. 480 := 200;
      Resize_Side : Boolean := False;
      Folder : Viewer_Chooser.Listing;
      Annotating : Local.Annotation_Change;
      Has_Page : Boolean := False;
      Waiting : Boolean := False;
      Tab_Held, Thumb_Held : Natural := 0;
   end record;
   Rests : array (1 .. Max_Windows) of Window_Rest;

   procedure Park is
      R : Window_Rest renames Rests (This);
   begin
      if Shells (This).Live then
         Accessibility_Node_Vectors.Move (R.Tree, Tree);
         R.Width := Width;
         R.Height := Height;
         R.Window_Width := Window_Width;
         R.Window_Height := Window_Height;
         R.Scale := Scale;
         R.Current := Current;
         R.Actions := Actions;
         R.Access_Focus := Access_Focus;
         R.Published_Tab := Published_Tab;
         R.Bridge_Failed := Bridge_Failed;
         R.Filling := Filling;
         R.Dialog := Dialog;
         R.Interrupted := Interrupted;
         R.Intent := Intent;
         R.Mark_Index := Mark_Index;
         R.Finding := Finding;
         R.Pen := Pen;
         R.Saved_Extension := Saved_Extension;
         R.Editing := Editing;
         R.Message := Message;
         R.Caret := Caret;
         R.Origin := Origin;
         R.Field := Field;
         R.Controls := Controls;
         R.Count := Count;
         R.Sidebar := Sidebar;
         R.Focused := Focused;
         R.Choosing := Choosing;
         R.Browsing := Browsing;
         R.Presenting := Presenting;
         R.Presented_Full_Screen := Presented_Full_Screen;
         R.Advancing := Advancing;
         R.Presented_Layout := Presented_Layout;
         R.Presented_Sizing := Presented_Sizing;
         R.Presented_Factor := Presented_Factor;
         R.Next_Advance := Next_Advance;
         R.Measuring := Measuring;
         R.Measure_Points := Measure_Points;
         R.Measure_Page := Measure_Page;
         R.Measure_From := Measure_From;
         R.Cropping := Cropping;
         R.Redacting := Redacting;
         R.Crop_Points := Crop_Points;
         R.Crop_Page := Crop_Page;
         R.Crop_From := Crop_From;
         R.Placing := Placing;
         R.Linking := Linking;
         R.Area_For := Area_For;
         R.Signing := Signing;
         R.Place_Page := Place_Page;
         R.Place_Every := Place_Every;
         R.Place_Box := Place_Box;
         R.Place_Opacity := Place_Opacity;
         R.Measure_To := Measure_To;
         R.Snapping := Snapping;
         R.Snap_Points := Snap_Points;
         R.Snap_X := Snap_X;
         R.Snap_Y := Snap_Y;
         R.Snap_Region := Snap_Region;
         R.Split := Split;
         R.Left_Tab := Left_Tab;
         R.Right_Tab := Right_Tab;
         R.Split_Column := Split_Column;
         R.Palette := Palette;
         R.Entering := Entering;
         R.Zooming := Zooming;
         R.Information := Information;
         R.Searching := Searching;
         R.Drag_Text := Drag_Text;
         R.Draft := Draft;
         R.Drag_Start := Drag_Start;
         R.Visible := Visible;
         R.Visible_Count := Visible_Count;
         R.Lens_Pages := Lens_Pages;
         R.Lens_Count := Lens_Count;
         R.Command_List := Command_List;
         R.Panel_Mode := Panel_Mode;
         R.Address := Address;
         R.Address_Shown := Address_Shown;
         R.Thumbs := Thumbs;
         R.Side_Width := Side_Width;
         R.Resize_Side := Resize_Side;
         R.Folder := Folder;
         R.Annotating := Annotating;
         R.Has_Page := Has_Page;
         R.Waiting := Waiting;
         R.Tab_Held := Tab_Held;
         R.Thumb_Held := Thumb_Held;
      end if;
   end Park;

   procedure Load is
      R : Window_Rest renames Rests (This);
   begin
      Accessibility_Node_Vectors.Move (Tree, R.Tree);
         Width := R.Width;
         Height := R.Height;
         Window_Width := R.Window_Width;
         Window_Height := R.Window_Height;
         Scale := R.Scale;
         Current := R.Current;
         Actions := R.Actions;
         Access_Focus := R.Access_Focus;
         Published_Tab := R.Published_Tab;
         Bridge_Failed := R.Bridge_Failed;
         Filling := R.Filling;
         Dialog := R.Dialog;
         Interrupted := R.Interrupted;
         Intent := R.Intent;
         Mark_Index := R.Mark_Index;
         Finding := R.Finding;
         Pen := R.Pen;
         --  The pen last chosen, in this window or in the settings window.
         Pen.Color := Settings.Pen_Color;
         Pen.Width := Settings.Pen_Width;
         Saved_Extension := R.Saved_Extension;
         Editing := R.Editing;
         Message := R.Message;
         Caret := R.Caret;
         Origin := R.Origin;
         Field := R.Field;
         Controls := R.Controls;
         Count := R.Count;
         Sidebar := R.Sidebar;
         Focused := R.Focused;
         Choosing := R.Choosing;
         Browsing := R.Browsing;
         Presenting := R.Presenting;
         Presented_Full_Screen := R.Presented_Full_Screen;
         Advancing := R.Advancing;
         Presented_Layout := R.Presented_Layout;
         Presented_Sizing := R.Presented_Sizing;
         Presented_Factor := R.Presented_Factor;
         Next_Advance := R.Next_Advance;
         Measuring := R.Measuring;
         Measure_Points := R.Measure_Points;
         Measure_Page := R.Measure_Page;
         Measure_From := R.Measure_From;
         Cropping := R.Cropping;
         Redacting := R.Redacting;
         Crop_Points := R.Crop_Points;
         Crop_Page := R.Crop_Page;
         Crop_From := R.Crop_From;
         Placing := R.Placing;
         Linking := R.Linking;
         Area_For := R.Area_For;
         Signing := R.Signing;
         Place_Page := R.Place_Page;
         Place_Every := R.Place_Every;
         Place_Box := R.Place_Box;
         Place_Opacity := R.Place_Opacity;
         Measure_To := R.Measure_To;
         Snapping := R.Snapping;
         Snap_Points := R.Snap_Points;
         Snap_X := R.Snap_X;
         Snap_Y := R.Snap_Y;
         Snap_Region := R.Snap_Region;
         Split := R.Split;
         Left_Tab := R.Left_Tab;
         Right_Tab := R.Right_Tab;
         Split_Column := R.Split_Column;
         Palette := R.Palette;
         Entering := R.Entering;
         Zooming := R.Zooming;
         Information := R.Information;
         Searching := R.Searching;
         Drag_Text := R.Drag_Text;
         Draft := R.Draft;
         Drag_Start := R.Drag_Start;
         Visible := R.Visible;
         Visible_Count := R.Visible_Count;
         Lens_Pages := R.Lens_Pages;
         Lens_Count := R.Lens_Count;
         Command_List := R.Command_List;
         Panel_Mode := R.Panel_Mode;
         Address := R.Address;
         Address_Shown := R.Address_Shown;
         Thumbs := R.Thumbs;
         Side_Width := R.Side_Width;
         Resize_Side := R.Resize_Side;
         Folder := R.Folder;
         Annotating := R.Annotating;
         Has_Page := R.Has_Page;
         Waiting := R.Waiting;
         Tab_Held := R.Tab_Held;
         Thumb_Held := R.Thumb_Held;
   end Load;

   procedure Switch_To (To : Positive) is
   begin
      if To /= This then
         Park;
         This := To;
         Load;
      end if;
   end Switch_To;

   procedure Free is new Ada.Unchecked_Deallocation (Window, Window_Access);
   procedure Free is new Ada.Unchecked_Deallocation (GPU.Vulkan_Renderer, Device_Access);
   procedure Free is new Ada.Unchecked_Deallocation (Views, Views_Access);

   function Handle_Of (I : Positive) return W.Window_Reference is
     (W.Window (Shells (I).Shell.all)'Unchecked_Access);

   function Owner (Id : Session_Id) return Positive is
   begin
      if Id /= 0 then
         for I in Shells'Range loop
            if Shells (I).Live and then (for some V of Shells (I).Pages.all => V.Id = Id) then
               return I;
            end if;
         end loop;
      end if;
      return This;
   end Owner;

   function Open_Count return Natural is
      Result : Natural := 0;
   begin
      for S of Shells loop
         if S.Live and then not S.Doomed then
            Result := Result + 1;
         end if;
      end loop;
      return Result;
   end Open_Count;

   procedure Show_Tab (To, Tab : Positive) is
      Back : constant Positive := This;
   begin
      Switch_To (To);
      Select_Tab (Tab);
      Switch_To (Back);
      Focus_Window := To;
      Shells (To).Shell.Dirty := True;
      if not Headless and then Shells (To).Made then
         Glfw.Windows.Focusing.Request (Handle_Of (To));
      end if;
   end Show_Tab;

   --  Where a window's top left corner is on the screen. Headless windows
   --  stand side by side.
   procedure Origin (I : Positive; X, Y : out Integer) is
      CX, CY : W.Coordinate;
   begin
      if not Headless and then Shells (I).Made then
         W.Get_Position (Handle_Of (I), CX, CY);
         X := Integer (CX);
         Y := Integer (CY);
      else
         X := (I - 1) * 1100;
         Y := 0;
      end if;
   end Origin;

   function Open_Window return Boolean is
   begin
      if Headless and then Smoke then
         if GPU.Initialize_Headless (Device.all, Width, Height) /= GPU.Vulkan_Swapchain_Ready then
            return False;
         end if;
         Shells (This).Made := True;
         GPU.Set_Readback_Enabled (Device.all, True);
      elsif not Headless then
         if not Started then
            if not Glfw.Open_Requests.Install and then Hostkit.Host.Current = Hostkit.Host.MacOS and then Smoke then
               return False;
            end if;
            Glfw.Init;
            Started := True;
            Access_Session.Start;
            Attached := True;
         end if;
         GPU.Configure_Window_Hints (Resizable => True, Visible => True);
         W.Init (Native, Glfw.Size (Window_Width), Glfw.Size (Window_Height), Text ("title"));
         Shells (This).Made := True;
         W.Enable_Callback (Native, W.Callbacks.Refresh);
         W.Enable_Callback (Native, W.Callbacks.Key);
         W.Enable_Callback (Native, W.Callbacks.Char);
         W.Enable_Callback (Native, W.Callbacks.Mouse_Position);
         W.Enable_Callback (Native, W.Callbacks.Mouse_Enter);
         W.Enable_Callback (Native, W.Callbacks.Mouse_Button);
         W.Enable_Callback (Native, W.Callbacks.Mouse_Scroll);
         Paths.Watch (Native, Win.Drops'Access, 33);
         Shells (This).Watching := True;
         W.Show (Native);
         Access_Session.Attach_Window (Window_Key (This), W.Native.Handle (Native));
         if Finder_Test and then This = 1 then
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
         GPU.Set_Readback_Enabled (Device.all, Smoke);
      end if;
      return True;
   end Open_Window;

   procedure New_Window (Made : out Natural; Wide, High : Natural := 0) is
      Back : constant Positive := This;
      X, Y : Integer;
   begin
      Made := 0;
      for I in Shells'Range loop
         if not Shells (I).Live then
            Made := I;
            exit;
         end if;
      end loop;
      if Made = 0 then
         Message := To_Unbounded_String (Text ("window_limit"));
         return;
      end if;
      Origin (Back, X, Y);
      Shells (Made) := (Shell => new Window, Screen => new GPU.Vulkan_Renderer, Pages => new Views, Live => True,
                        others => <>);
      declare
         Fresh : Window_Rest;
      begin
         Fresh.Window_Width := (if Wide > 0 then Wide else Window_Width);
         Fresh.Window_Height := (if High > 0 then High else Window_Height);
         Fresh.Width := (if Wide > 0 then Natural (Long_Float (Wide) * Scale) else Width);
         Fresh.Height := (if High > 0 then Natural (Long_Float (High) * Scale) else Height);
         Fresh.Scale := Scale;
         Rests (Made) := Fresh;
      end;
      Rests (Made).Pen.Color := Settings.Pen_Color;
      Rests (Made).Pen.Width := Settings.Pen_Width;
      Switch_To (Made);
      if Open_Window then
         if not Headless then
            W.Set_Position (Native, W.Coordinate (X + 32), W.Coordinate (Y + 32));
         end if;
         Focus_Window := Made;
         Win.Dirty := True;
      else
         Shells (Made).Doomed := True;
         Made := 0;
      end if;
      Switch_To (Back);
      if Made = 0 then
         Message := To_Unbounded_String (Text ("window_limit"));
      end if;
   end New_Window;

   procedure Move_Tab (To : Natural := 0) is
      Moved : constant View := Tabs (Current);
      Target : Natural := To;
      Slot : Natural := 0;
   begin
      if Moved.Id = 0 then
         return;
      end if;
      if Target = 0 then
         New_Window (Target);
      end if;
      if Target = 0 or else Target = This then
         return;
      end if;
      for I in Shells (Target).Pages'Range loop
         if Shells (Target).Pages (I).Id = 0 then
            Slot := I;
            exit;
         end if;
      end loop;
      if Slot = 0 then
         Message := To_Unbounded_String (Text ("limit"));
         return;
      end if;
      Shells (Target).Pages (Slot) := Moved;
      Tabs (Current) := (others => <>);
      if Split and then Current in Left_Tab | Right_Tab then
         Split := False;
      end if;
      for Step in 1 .. Tabs.all'Length loop
         declare
            Next : constant Positive := 1 + (Current - 1 + Step) mod Tabs.all'Length;
         begin
            if Tabs (Next).Id /= 0 then
               Select_Tab (Next);
               exit;
            end if;
         end;
      end loop;
      Move_View (App, Moved.Id);
      Win.Dirty := True;
      Show_Tab (Target, Slot);
   end Move_Tab;

   --  The number of open tabs before tab I.
   function Count_Before (I : Positive) return Natural is
      Count : Natural := 0;
   begin
      for J in Tabs.all'First .. I - 1 loop
         if Tabs (J).Id /= 0 then
            Count := Count + 1;
         end if;
      end loop;
      return Count;
   end Count_Before;

   function Tab_Place (I : Positive) return Natural is (Count_Before (I));

   procedure Place_Tab (I : Positive; Place : Natural) is
      Old : constant Views := Tabs.all;
      Order : array (1 .. Old'Length) of Natural := [others => 0];
      Count : Natural := 0;
      Map : array (Old'Range) of Natural := [others => 0];
      Target : Natural;
   begin
      for J in Old'Range loop
         if Old (J).Id /= 0 and then J /= I then
            Count := Count + 1;
            Order (Count) := J;
         end if;
      end loop;
      Target := Natural'Min (Place, Count) + 1;
      Order (Target + 1 .. Count + 1) := Order (Target .. Count);
      Order (Target) := I;
      Count := Count + 1;
      if Order (1 .. Count) = [for J in 1 .. Count => J] then
         return;
      end if;
      Tabs.all := [others => <>];
      for K in 1 .. Count loop
         Tabs (K) := Old (Order (K));
         Map (Order (K)) := K;
      end loop;
      Current := Map (Current);
      Left_Tab := (if Map (Left_Tab) > 0 then Map (Left_Tab) else Left_Tab);
      Right_Tab := (if Map (Right_Tab) > 0 then Map (Right_Tab) else Right_Tab);
      Win.Dirty := True;
   end Place_Tab;

   --  Let go on its own tab bar: the tab takes the place it was let go at.
   procedure Drop_On_Bar (X, Held : Integer) is
      Page_X : constant Integer := Integer (Long_Float (X) * Scale);
      Bar_X : constant Integer := (if RTL then Width - Page_X - 1 else Page_X);
   begin
      if Held in Tabs.all'Range and then Tabs (Held).Id /= 0 and then Bar_X >= 0 then
         Place_Tab (Held, Count_Before (First_Tab) + Bar_X / Tab_Span);
      end if;
      Win.Dirty := True;
   end Drop_On_Bar;

   --  The other window that shows documents at a point on the screen, or 0.
   function Window_At (PX, PY : Integer) return Natural is
      OX, OY : Integer;
   begin
      for I in Shells'Range loop
         if I /= This and then Shells (I).Live and then not Shells (I).Doomed and then not Shells (I).Settings_Only then
            Origin (I, OX, OY);
            if PX in OX .. OX + Rests (I).Window_Width - 1 and then PY in OY .. OY + Rests (I).Window_Height - 1 then
               return I;
            end if;
         end if;
      end loop;
      return 0;
   end Window_At;

   procedure Let_Go_Tab (X, Y, Held : Integer) is
      Bar_Bottom : constant Integer := Integer (72.0 / Scale) + 48;
      OX, OY, PX, PY : Integer;
      Others_Open : Natural := 0;
   begin
      if X in 0 .. Window_Width and then Y in -48 .. Bar_Bottom then
         Drop_On_Bar (X, Held);
         return;
      end if;
      Origin (This, OX, OY);
      PX := OX + X;
      PY := OY + Y;
      if Window_At (PX, PY) > 0 then
         Move_Tab (Window_At (PX, PY));
         return;
      end if;
      for T of Tabs.all loop
         if T.Id /= 0 then
            Others_Open := Others_Open + 1;
         end if;
      end loop;
      if Others_Open > 1 then
         Move_Tab;
         if not Headless and then Focus_Window /= This and then Shells (Focus_Window).Made then
            W.Set_Position (Handle_Of (Focus_Window), W.Coordinate (PX - 40), W.Coordinate (PY - 20));
         end if;
      end if;
   end Let_Go_Tab;

   function Carry_Tab (E : Event) return Boolean is
   begin
      if Tab_Held = 0 or else not (E.Dragging or else E.Released) then
         return False;
      elsif E.Released then
         declare
            Held : constant Positive := Tab_Held;
         begin
            Tab_Held := 0;
            Win.Hold := False;
            Let_Go_Tab (E.X, E.Y, Held);
         end;
      end if;
      return True;
   end Carry_Tab;

   function Carry_Thumb (E : Event) return Boolean is
      Tab : View renames Tabs (Current);
      Count : constant Natural := Inspect (App, Tab.Id).Pages;
      Page_X : constant Integer := Integer (Long_Float (E.X) * Scale);
      X : constant Integer := (if RTL then Width - Page_X - 1 else Page_X);
      Y : constant Integer := Integer (Long_Float (E.Y) * Scale);
      Start : constant Positive := Integer'Max (1, Tab.Thumb_Start);
   begin
      if Thumb_Held = 0 or else not (E.Dragging or else E.Released) then
         return False;
      elsif E.Released then
         declare
            Held : constant Positive := Thumb_Held;
            To : constant Positive :=
              Integer'Max (1, Integer'Min (Count, Start + Integer'Max (0, Y - 114) / Thumb_Row));
         begin
            Thumb_Held := 0;
            Win.Hold := False;
            if X not in 0 .. Side_Width - 1 or else Count = 0 then
               null;
            elsif To = Held then
               Jump (Shown (Tab, Held, Count));
            else
               Move_Thumb (Held, To);
            end if;
         end;
      end if;
      return True;
   end Carry_Thumb;

   --  Give the keyboard to another open window than This.
   procedure Pass_Focus is
   begin
      for I in Shells'Range loop
         if Shells (I).Live and then not Shells (I).Doomed then
            Focus_Window := I;
            Shells (I).Shell.Dirty := True;
            exit;
         end if;
      end loop;
      if not Headless and then Shells (Focus_Window).Made then
         Glfw.Windows.Focusing.Request (Handle_Of (Focus_Window));
      end if;
   end Pass_Focus;

   --  End what the closing window started that other windows share.
   procedure End_Shared_Work is
   begin
      if Browser_Window = This then
         declare
            Unused : Viewer_Chooser.Listing;
         begin
            Browser.Collect (Unused);
         end;
         Browser_Window := 0;
      end if;
      if Speech_Window = This then
         if not Headless then
            Viewer_Speech.Stop;
         end if;
         Reading_Aloud := False;
         Speech_Window := 0;
      end if;
      if Copy_Window = This then
         Copy_Window := 0;
      end if;
      if Closing_Window = This then
         Closing := False;
         Closing_Window := 0;
      end if;
   end End_Shared_Work;

   procedure Close_Window is
      --  The open windows that show documents; the settings window closes with the last of them, as in Files.
      Browsers : Natural := 0;
   begin
      for S of Shells loop
         if S.Live and then not S.Doomed and then not S.Settings_Only then
            Browsers := Browsers + 1;
         end if;
      end loop;
      if not Shells (This).Settings_Only and then Browsers <= 1 then
         Execute (Quit);
         return;
      end if;
      for T of Tabs.all loop
         if T.Id /= 0 then
            if T.Slot > 0 then
               States (T.Slot).Due := Time_First;
            end if;
            Forget (T);
            Close (App, T.Id);
            T := (others => <>);
         end if;
      end loop;
      End_Shared_Work;
      Clear (Entry_Text);
      Shells (This).Doomed := True;
      if Focus_Window = This then
         Pass_Focus;
      end if;
   end Close_Window;

   procedure Open_Settings_Window is
      Made : Natural;
   begin
      for I in Shells'Range loop
         if Shells (I).Live and then not Shells (I).Doomed and then Shells (I).Settings_Only then
            Focus_Window := I;
            Shells (I).Shell.Dirty := True;
            if not Headless and then Shells (I).Made then
               Glfw.Windows.Focusing.Request (Handle_Of (I));
            end if;
            return;
         end if;
      end loop;
      --  Files' settings window is 760 by 680 before the display's scale.
      New_Window (Made, 760, 680);
      if Made > 0 then
         Shells (Made).Settings_Only := True;
         Rests (Made).Dialog := Settings_Pane;
         if not Headless then
            W.Set_Title (Handle_Of (Made), Text ("show_settings"));
         end if;
      end if;
   end Open_Settings_Window;

   procedure Release (I : Positive) is
      S : Window_Shell renames Shells (I);
   begin
      if Attached then
         Access_Session.Forget (Window_Key (I));
      end if;
      if S.Made and then (Started or else (Headless and then Smoke)) then
         GPU.Shutdown (S.Screen.all);
      end if;
      if Started then
         if S.Watching then
            Paths.Forget (Handle_Of (I));
         end if;
         if W.Initialized (Handle_Of (I)) then
            W.Destroy (Handle_Of (I));
         end if;
      end if;
      Free (S.Shell);
      Free (S.Screen);
      Free (S.Pages);
      S := (others => <>);
      Rests (I).Tree.Clear;
      Rests (I).Folder := (others => <>);
   end Release;

   procedure Release_Closed is
   begin
      for I in Shells'Range loop
         if Shells (I).Live and then Shells (I).Doomed then
            if This = I then
               for J in Shells'Range loop
                  if Shells (J).Live and then not Shells (J).Doomed then
                     This := J;
                     Load;
                     exit;
                  end if;
               end loop;
            end if;
            Release (I);
         end if;
      end loop;
      if not Shells (Focus_Window).Live then
         Focus_Window := This;
      end if;
   end Release_Closed;

   procedure Cleanup is
   begin
      Viewer_Players.Stop (Player);
      Play_Slot := 0;
      Clear (Entry_Text);
      if Attached then
         for I in Shells'Range loop
            if Shells (I).Live then
               Access_Session.Forget (Window_Key (I));
            end if;
         end loop;
         Attached := False;
         Access_Session.Stop;
      end if;
      Shutdown (App);
      for I in Shells'Range loop
         if Shells (I).Live then
            Release (I);
         end if;
      end loop;
      if Started then
         Started := False;
         Glfw.Shutdown;
      end if;
   end Cleanup;
   procedure Keep_Session is
      Back : constant Positive := This;
      Order : array (1 .. Max_Windows) of Natural := [others => 0];
      Count : Natural := 1;
   begin
      Order (1) := Focus_Window;
      for I in Shells'Range loop
         if I /= Focus_Window and then Shells (I).Live and then not Shells (I).Doomed then
            Count := Count + 1;
            Order (Count) := I;
         end if;
      end loop;
      Settings.Session.Clear;
      for K in 1 .. Count loop
         if Shells (Order (K)).Live then
            Switch_To (Order (K));
            declare
               Item : Viewer_Settings.Saved_Window;
            begin
               for I in Tabs.all'Range loop
                  if Tabs (I).Id /= 0 then
                     Item.Files.Append (To_String (Tabs (I).Source));
                     if I = Current then
                        Item.Active := Natural (Item.Files.Length);
                     end if;
                  end if;
               end loop;
               if not Item.Files.Is_Empty then
                  Settings.Session.Append (Item);
               end if;
            end;
         end if;
      end loop;
      Switch_To (Back);
   end Keep_Session;

   procedure Restore_Session is
      function Present (Name : String) return Boolean is
        (Ada.Directories.Exists (Name)
         and then Ada.Directories."=" (Ada.Directories.Kind (Name), Ada.Directories.Ordinary_File));

      --  Open the files of one saved window in the current window, then select its tab.
      procedure Reopen (Item : Viewer_Settings.Saved_Window) is
      begin
         for Name of Item.Files loop
            if Present (Name) then
               Add (Name);
            end if;
         end loop;
         if Item.Active > 0 then
            for I in Tabs.all'Range loop
               if Tabs (I).Id /= 0 and then To_String (Tabs (I).Source) = Item.Files (Item.Active) then
                  Select_Tab (I);
               end if;
            end loop;
         end if;
      end Reopen;

      Made : Natural;
   begin
      if not Files.Is_Empty or else Finder_Test or else not Persistent or else not Settings.Restore_Session then
         return;
      end if;
      for K in Settings.Session.First_Index .. Settings.Session.Last_Index loop
         declare
            Item : constant Viewer_Settings.Saved_Window := Settings.Session (K);
         begin
            if K = Settings.Session.First_Index then
               Reopen (Item);
            elsif (for some Name of Item.Files => Present (Name)) then
               New_Window (Made);
               exit when Made = 0;
               Switch_To (Made);
               Reopen (Item);
               Switch_To (1);
            end if;
         end;
      end loop;
      Focus_Window := 1;
      Win.Dirty := True;
   end Restore_Session;

end Windowing;
