with Guikit.Input;
separate (Viewer_Desktop.Show)
procedure Handle (E : Event) is
   Tab : View renames Tabs (Current);
   Info : constant Snapshot := Inspect (App, Tab.Id);
   R : Reading renames Tab.Reader;
   Key : constant K.Key := E.Key;
   Page_X : constant Integer := Integer (Long_Float (E.X) * Scale);
   X : constant Integer := (if RTL then Width - Page_X - 1 else Page_X);
   Y : constant Integer := Integer (Long_Float (E.Y) * Scale);
   procedure Shortcut (Slot : Positive) is
      Action : constant Config.Action := Settings.Bindings (Slot);
   begin
      if Action /= Config.Unassigned then
         Execute (Bound (Action));
      end if;
   end Shortcut;
   procedure Number_Input is
      Presets : constant array (1 .. 12) of Positive := [10, 25, 50, 75, 100, 125, 150, 200, 300, 400, 600, 800];
      Value : constant Natural := (if Wide.Length (Field) = 0 then 0
                                   else Natural'Value (UTF.Encode (Wide.To_Wide_Wide_String (Field))));
      Target : Natural := Value;
   begin
      if Key = K.Escape then
         Entering := False;
      elsif Key = K.Enter then
         if Zooming then
            if Value not in 10 .. 800 then
               Message := To_Unbounded_String (Text ("zoom_hint"));
               return;
            end if;
            Set_Zoom (Long_Float (Value) / 100.0);
         else
            Jump (Value);
         end if;
         Entering := False;
      elsif Zooming and then Key in K.Up | K.Down then
         if Target = 0 then
            Target := Natural (Tab.Factor * 100.0);
         end if;
         if Key = K.Up then
            Value_Up : for P of Presets loop
               if P > Target then
                  Target := P;
                  exit Value_Up;
               end if;
            end loop Value_Up;
         else
            for P of reverse Presets loop
               if P < Target then
                  Target := P;
                  exit;
               end if;
            end loop;
         end if;
         declare
            S : constant String := Target'Image;
         begin
            Field := Wide.To_Unbounded_Wide_Wide_String (UTF.Decode (S (2 .. S'Last)));
            Caret := Wide.Length (Field);
            Origin := 0;
         end;
      else
         Edit (Field, E, (if Zooming then 3 else 5), True);
      end if;
   end Number_Input;
   function Hit return VT.Caret is
      Pointer : constant Geometry.Point := (Long_Float (Page_X), Long_Float (Y));
   begin
      for I in 1 .. Visible_Count loop
         declare
            V : Visible_Page renames Visible (I);
            P : Placement renames V.Mapping;
         begin
            if V.Id = Tab.Id and then Pointer.X in P.Origin.X .. P.Origin.X + Long_Float (P.Width)
              and then Pointer.Y in P.Origin.Y .. P.Origin.Y + Long_Float (P.Height)
            then
               return (Page => V.Page, Hit => True, Distance => 4.0 / Tab.Factor,
                       Point => Inverse (P, Pointer), others => <>);
            end if;
         end;
      end loop;
      return (others => <>);
   end Hit;
   procedure Launch_Address is
   begin
      declare
         Args : Hostkit.String_Vectors.Vector;
      begin
         if Hostkit.Host.Current = Hostkit.Host.Linux then
            Args.Append (To_Unbounded_String ("open"));
         end if;
         Args.Append (Address);
         if not (case Hostkit.Host.Current is
                    when Hostkit.Host.Linux => Hostkit.Process.Launch ("/usr/bin/gio", Args),
                    when Hostkit.Host.MacOS => Hostkit.Process.Launch ("/usr/bin/open", Args),
                    when Hostkit.Host.Windows => Hostkit.Process.Open_Native (To_String (Address)),
                    when Hostkit.Host.Unsupported => False)
         then
            Message := To_Unbounded_String (Text ("blocked"));
         end if;
         Address := Null_Unbounded_String;
      end;
   end Launch_Address;

   procedure Address_Input is
   begin
      if Key = K.Escape then
         Address := Null_Unbounded_String;
      elsif E.Primary and then Key = K.C and then not Headless and then Allowed (App, Tab.Id, Copy_Text) then
         W.Clipboard.Set (Native, To_String (Address));
      elsif Key = K.Enter and then not Headless and then Viewer_Details.Web (To_String (Address))
        and then Info.Pages > 0 and then not Info.Changed and then Can_Launch and then Address_Shown
      then
         Launch_Address;
      end if;
   exception
      when Glfw.Operation_Exception => Message := To_Unbounded_String (Text ("clipboard_error"));
   end Address_Input;

   procedure Search_Input is
   begin
      if Key = K.Escape then
         Searching := False;
      elsif Key = K.Enter then
         Cancel_Text (App, Tab.Id, VT.Find);
         Cancel_Text (App, Tab.Id, VT.Select_Range);
         R := (others => <>);
         R.Query := Draft;
         R.Query.First.Page := 1;
         R.Query.Cursor := Search.From_Start;
         R.Scanning := Wide.Length (Draft.Query) > 0;
         Searching := False;
         Message := Null_Unbounded_String;
      elsif Key = K.F2 then
         Draft.Literal := not Draft.Literal;
      elsif Key = K.F3 then
         Draft.Words := not Draft.Words;
      elsif Key = K.F4 then
         Draft.Invisible := not Draft.Invisible;
      elsif E.Click then
         --  A click on an option's chip turns it on or off, as its key does.
         declare
            Side : constant Natural := (if Sidebar_Shown then Side_Width else 0);
            Boxes : constant Search_Boxes :=
              Search_Layout (Side + 22, Width - Info_Room - 22, Text ("literal"), Text ("words"), Text ("invisible"));
            function Hit (I : Positive) return Boolean is
              (X in Boxes (I).X .. Boxes (I).X + Boxes (I).Width - 1
               and then Y in Boxes (I).Y .. Boxes (I).Y + Boxes (I).Height - 1);
         begin
            if Hit (1) then
               Draft.Literal := not Draft.Literal;
            elsif Hit (2) then
               Draft.Words := not Draft.Words;
            elsif Hit (3) then
               Draft.Invisible := not Draft.Invisible;
            end if;
         end;
      else
         Edit (Draft.Query, E, Search.Max_Query_Length);
      end if;
   end Search_Input;

   --  The command palette takes keys as Files' does: typing searches, the arrows move, Enter or a click runs the
   --  command, and Escape, the close button or a click outside closes it.
   procedure Menu_Input is
      package CP renames Guikit.Command_Palette;
      function Inside (Role : Guikit.Draw.Accessibility_Role) return Boolean is
        (for some N of Pane_Nodes => Guikit.Draw."=" (N.Role, Role)
           and then X in N.X .. N.X + N.Width - 1 and then Y in N.Y .. N.Y + N.Height - 1);
      procedure Run is
         Id : constant Natural := CP.Selected_Id (Command_List);
      begin
         if Id > 0 and then Enabled (Command'Val (Id - 1)) then
            Palette := False;
            Execute (Command'Val (Id - 1));
         end if;
      end Run;
   begin
      if Key = K.Escape or else Key = K.F1 then
         Palette := False;
      elsif Key = K.Enter then
         Run;
      elsif E.Click then
         if Inside (Guikit.Draw.Role_Button) or else not Inside (Guikit.Draw.Role_Dialog) then
            Palette := False;
         elsif CP.Click (Command_List, X, Y) then
            Run;
         end if;
      elsif E.Char /= Wide_Wide_Character'Val (0) then
         CP.Insert (Command_List, UTF.Encode ([1 => E.Char]));
      elsif CP.Handle_Key (Command_List, Glfw.Input.Keys.Codes.To_Key_Code (Key),
                           [Guikit.Input.Control_Key => E.Primary, Guikit.Input.Shift_Key => E.Shift,
                            Guikit.Input.Alt_Key => E.Alt, others => False])
      then
         null;
      end if;
   end Menu_Input;

   --  A click on a part of the chooser presses it, as the last frame drew them; outside the dialog it closes it.
   procedure Chooser_Click is
   begin
      for N in reverse 1 .. Natural'Min (Pane_Nodes.Last_Index, Chooser_Parts.Last_Index) loop
         declare
            Node : constant Guikit.Draw.Accessibility_Node := Pane_Nodes (N);
         begin
            if X in Node.X .. Node.X + Node.Width - 1 and then Y in Node.Y .. Node.Y + Node.Height - 1 then
               Chooser_Press (Chooser_Parts (N), N);
               return;
            end if;
         end;
      end loop;
      Choosing := False;
   end Chooser_Click;
   --  What is typed in the chooser's name field, or taken back with Backspace, choosing the first entry it begins.
   procedure Chooser_Type is
      Typed : Unbounded_String renames Folder.Nav.Typed;
   begin
      if Key = K.Backspace then
         --  A whole character: its continuation bytes, then its first.
         while Length (Typed) > 1 and then Character'Pos (Element (Typed, Length (Typed))) in 16#80# .. 16#BF# loop
            Delete (Typed, Length (Typed), Length (Typed));
         end loop;
         if Length (Typed) > 0 then
            Delete (Typed, Length (Typed), Length (Typed));
         end if;
      else
         Append (Typed, UTF.Encode ([1 => E.Char]));
      end if;
      Viewer_Chooser.Seek_Typed (Folder);
   end Chooser_Type;
   --  The entry an arrow, the wheel, Page Up or Down, Home or End chooses.
   function Chooser_Moved return Natural is
      Count : constant Natural := Folder.Names.Last_Index;
      Page : constant Positive := Chooser_Rows (Width, Height);
   begin
      return (if Key = K.Up or else E.DY > 0 then Integer'Max (1, Folder.Selected - 1)
              elsif Key = K.Down or else E.DY < 0 then Integer'Min (Count, Folder.Selected + 1)
              elsif Key = K.Page_Up then Integer'Max (1, Folder.Selected - Page)
              elsif Key = K.Page_Down then Integer'Min (Count, Folder.Selected + Page)
              elsif Key = K.Home then 1 elsif Key = K.Key_End then Count else Folder.Selected);
   end Chooser_Moved;
   --  The chooser's keys, as Files': the arrows choose an entry, Enter opens it, Alt and the arrows go back, forward
   --  and up, and what is typed goes into the name field.
   procedure Chooser_Input is
   begin
      if Key = K.Escape then
         Choosing := False;
      elsif Browsing then
         null;
      elsif E.Click then
         Chooser_Click;
      elsif Key = K.Enter then
         Chooser_Press (Open_Part);
      elsif E.Alt and then Key in K.Left | K.Right | K.Up then
         Chooser_Press (if Key = K.Left then Back_Part elsif Key = K.Right then Forward_Part else Up_Part);
      elsif Key = K.Backspace or else (E.Char >= ' ' and then not E.Primary) then
         Chooser_Type;
      elsif Folder.Names.Last_Index > 0 then
         Folder.Selected := Chooser_Moved;
      end if;
   end Chooser_Input;

   procedure Password_Input is
   begin
      case Key is
         when K.Escape =>
            Clear (Entry_Text);
            Cancel_Open (App, Tab.Id);
         when K.Enter => Answer (App, Tab.Id, Entry_Text, Status);
         when K.Backspace => Backspace (Entry_Text);
         when others => Type_Character (Entry_Text, E.Char);
      end case;
   end Password_Input;

   procedure Continue_Drag is
   begin
      declare
         Target : constant VT.Caret := Hit;
      begin
         if Target.Hit then
            Select_Text (Drag_Start, Target);
         end if;
      end;
      if Y < 85 or else Y > Height - 44 then
         Tab.Y := Tab.Y + (if Y < 85 then 24.0 else -24.0);
         Move_View (App, Tab.Id);
      end if;
   end Continue_Drag;

   procedure Extend_Selection is
   begin
      declare
         A : constant VT.Caret :=
           (if R.Selection.Kind = VT.Select_Range then R.Selection.First else (Page => Tab.Page, others => <>));
         B : VT.Caret := (if R.Selection.Kind = VT.Select_Range then R.Selection.Last else A);
      begin
         if Key = K.Left then
            B.Position := Integer'Max (1, B.Position - 1);
         elsif Key = K.Right then
            B.Position := B.Position + 1;
         elsif Key = K.Page_Up and then B.Page > 1 then
            B.Page := B.Page - 1;
            B.Position := 1;
         elsif Key = K.Page_Down and then B.Page < Info.Pages then
            B.Page := B.Page + 1;
            B.Position := 0;
         end if;
         if Tab.Page /= B.Page then
            Jump (B.Page);
         end if;
         Select_Text (A, B);
      end;
   end Extend_Selection;

   --  Whether the pointer is over the information pane, which sits at the window's end beside the document.
   function In_Info_Pane return Boolean is
     (Info_Room > 0 and then X >= Width - Info_Room and then Y in 76 .. Height - 32);
   function On_Canvas return Boolean is
     (Focused or else (Y in 76 .. Height - 32 and then (not Sidebar or else X > Side_Width) and then not In_Info_Pane));

   function Moving_Selection return Boolean is
     (Drag_Text and then E.Dragging and then not E.Click and then (E.DX /= 0 or else E.DY /= 0));

   function Has_Text return Boolean is
     (R.Scanning or else R.Selecting or else not R.Hits.Is_Empty
      or else R.Selection.Kind = VT.Select_Range or else Length (R.Notice) > 0);

   --  With the arrows, the thumbnail column goes to the page before or after in its order, a screenful with Page
   --  Up and Page Down, or its ends; Enter or Esc gives the arrows back to the page.
   procedure Thumb_Key is separate;

   procedure Move_Row is
   begin
      if Key = K.Delete then
         Execute (Leave_Out_Page);
      elsif Panel_Mode = Thumbnails then
         Thumb_Key;
      elsif Key = K.Up then
         Tab.Row := Integer'Max (1, Tab.Row - 1);
      elsif Key = K.Down then
         Tab.Row := Integer'Max (1, Integer'Min (Tab.Row + 1, Row_Count));
      else
         Pick_Row (Tab.Row, True);
      end if;
   end Move_Row;

   procedure Click_Sidebar is
      Close : constant Guikit.Layout.Close_Button_Layout := Side_Close (Side_Width);
   begin
      if Close.Visible and then X in Close.X .. Close.X + Close.Width - 1
        and then Y in Close.Y .. Close.Y + Close.Height - 1
      then
         Execute (Toggle_Sidebar);
      elsif Y < Side_Rows then
         Set_Section (if Panel_Mode = Section'Last then Thumbnails else Section'Succ (Panel_Mode));
      elsif Panel_Mode /= Thumbnails then
         Pick_Row (Integer'Max (1, Tab.Row - 4) + (Y - Side_Rows) / 28, True);
      elsif Integer'Max (1, Tab.Thumb_Start) + (Y - 114) / Thumb_Row <= Info.Pages then
         --  A press on a thumbnail also gives the column the arrows, as a click on a list does.
         Thumb_Held := Integer'Max (1, Tab.Thumb_Start) + (Y - 114) / Thumb_Row;
         Tab.Thumb_Keys := True;
         Win.Hold := True;
      end if;
   end Click_Sidebar;

   function Click_Link return Boolean is
   begin
      if Y not in 76 .. Height - 32 or else Tab.Panel.Page /= Tab.Page or else Tab.Fixed
        or else Tab.Mapping.Width = 0
      then
         return False;
      end if;
      declare
         use type Viewer_Details.Kind;
         P : constant Geometry.Point := Inverse (Tab.Mapping, (Long_Float (Page_X), Long_Float (Y)));
      begin
         for Item of Tab.Panel.Entries loop
            if Item.Category = Viewer_Details.Link
              and then P.X in Item.Bounds.Lower_Left.X .. Item.Bounds.Upper_Right.X
              and then P.Y in Item.Bounds.Lower_Left.Y .. Item.Bounds.Upper_Right.Y
            then
               Follow (Item.Target);
               return True;
            end if;
         end loop;
      end;
      return False;
   end Click_Link;

   --  A click on a form field: a check box or radio button changes at once, a text or choice field opens its
   --  dialog. The value is kept in the tab for a saved copy.
   function Click_Widget return Boolean is
      use type Viewer_Details.Kind;
   begin
      if Y not in 76 .. Height - 32 or else Tab.Panel.Page /= Tab.Page or else Tab.Fixed
        or else Tab.Mapping.Width = 0 or else not Allowed (App, Tab.Id, Fill_Form)
      then
         return False;
      end if;
      declare
         P : constant Geometry.Point := Inverse (Tab.Mapping, (Long_Float (Page_X), Long_Float (Y)));
      begin
         for Item of Tab.Panel.Entries loop
            if Item.Category = Viewer_Details.Widget
              and then P.X in Item.Bounds.Lower_Left.X .. Item.Bounds.Upper_Right.X
              and then P.Y in Item.Bounds.Lower_Left.Y .. Item.Bounds.Upper_Right.Y
            then
               Change_Field (Tab, Item);
               Win.Dirty := True;
               return True;
            end if;
         end loop;
      end;
      return False;
   end Click_Widget;

   --  A click on a file pinned to the page asks where to save it.
   function Click_File return Boolean is
   begin
      if Y not in 76 .. Height - 32 or else Tab.Fixed or else Tab.Mapping.Width = 0
        or else not Export_Enabled (Save_Copy)
      then
         return False;
      end if;
      declare
         P : constant Geometry.Point := Inverse (Tab.Mapping, (Long_Float (Page_X), Long_Float (Y)));
      begin
         for Item of Tab.Files loop
            if Item.File > 0 and then Item.File_Page = Tab.Page
              and then P.X in Item.Bounds.Lower_Left.X .. Item.Bounds.Upper_Right.X
              and then P.Y in Item.Bounds.Lower_Left.Y .. Item.Bounds.Upper_Right.Y
            then
               Save_File (Item.File, To_String (Item.Field_Name));
               return True;
            end if;
         end loop;
      end;
      return False;
   end Click_File;

   --  A click on a sound or video of the page plays it, or pauses and resumes it while it plays.
   function Click_Media return Boolean is
   begin
      if Y not in 76 .. Height - 32 or else Tab.Fixed or else Tab.Mapping.Width = 0 or else Tab.Media.Is_Empty then
         return False;
      end if;
      declare
         P : constant Geometry.Point := Inverse (Tab.Mapping, (Long_Float (Page_X), Long_Float (Y)));
      begin
         for K in 1 .. Tab.Media.Last_Index loop
            declare
               M : Viewer_Media.Summary renames Tab.Media (K);
            begin
               if M.Embedded and then M.Placed and then M.Page = Tab.Page
                 and then P.X in M.Rect.Lower_Left.X .. M.Rect.Upper_Right.X
                 and then P.Y in M.Rect.Lower_Left.Y .. M.Rect.Upper_Right.Y
               then
                  Press_Media (K);
                  return True;
               end if;
            end;
         end loop;
      end;
      return False;
   end Click_Media;

   function Click_Page return Boolean is (Click_Widget or else Click_Link or else Click_File or else Click_Media);

   --  A press on the tab bar: on a tab, which it shows and holds for a drag, or closes on its close button; on
   --  the New Tab button after them, which opens a document. Whether it was on the bar.
   function Click_Tab_Bar return Boolean is
      Pos : Natural := 0;
   begin
      if Focused or else Y not in 0 .. Tab_Bar_Height - 1 or else X < 0 then
         return False;
      end if;
      for I in First_Tab .. Tabs.all'Last loop
         exit when (Pos + 1) * Tab_Span > Width;
         if Tabs (I).Id /= 0 then
            if X / Tab_Span = Pos then
               Select_Tab (I);
               if X in Close_Of (Pos * Tab_Span).X .. Close_Of (Pos * Tab_Span).X + Close_Of (Pos * Tab_Span).Size - 1
               then
                  Execute (Close_Tab);
               else
                  Tab_Held := I;
                  Win.Hold := True;
               end if;
               return True;
            end if;
            Pos := Pos + 1;
         end if;
      end loop;
      if X in Pos * Tab_Span .. Pos * Tab_Span + Tab_Bar_Height - 1 then
         Execute (Choose);
      end if;
      return True;
   end Click_Tab_Bar;

   procedure Click_Controls is
   begin
      if Click_Tab_Bar then
         return;
      end if;
      for I in 1 .. Count loop
         declare
            B : Button renames Controls (I);
         begin
            if X in B.X .. B.X + B.Width - 1 and then Y in B.Y .. B.Y + B.Height - 1 then
               Execute (B.Op);
               return;
            end if;
         end;
      end loop;
   end Click_Controls;

   --  Open a source line in the configured editor, or show it when there is none.
   procedure Open_Source (Line : Viewer_SyncTeX.Source) is
      Number : constant String := Ada.Strings.Fixed.Trim (Line.Line'Image, Ada.Strings.Left);
      Where : constant String := To_String (Line.File) & ":" & Number;
      Words : Hostkit.String_Vectors.Vector;
      Program : Unbounded_String;
      Start : Positive := 1;
      Template : constant String := To_String (Settings.Source_Editor);
      function Fill (Word : String) return String is
         Value : Unbounded_String := To_Unbounded_String (Word);
         procedure Put (Mark, Text : String) is
            At_Mark : constant Natural := Index (Value, Mark);
         begin
            if At_Mark > 0 then
               Replace_Slice (Value, At_Mark, At_Mark + 1, Text);
            end if;
         end Put;
      begin
         Put ("%f", To_String (Line.File));
         Put ("%l", Number);
         return To_String (Value);
      end Fill;
   begin
      Message := To_Unbounded_String (Text ("source_line") & " " & Where);
      if Template = "" or else not Can_Launch then
         return;
      end if;
      for I in Template'Range loop
         if Template (I) = ' ' or else I = Template'Last then
            declare
               Last : constant Natural := (if Template (I) = ' ' then I - 1 else I);
            begin
               if Last >= Start then
                  if Program = Null_Unbounded_String then
                     Program := To_Unbounded_String (Fill (Template (Start .. Last)));
                  else
                     Words.Append (To_Unbounded_String (Fill (Template (Start .. Last))));
                  end if;
               end if;
            end;
            Start := I + 1;
         end if;
      end loop;
      if Program = Null_Unbounded_String or else not Hostkit.Process.Launch (To_String (Program), Words) then
         Message := To_Unbounded_String (Text ("blocked") & " " & Where);
      end if;
   end Open_Source;

   --  A primary click on the page looks its source line up in the SyncTeX file.
   --  @return True when the click was such a lookup.
   function Source_Click return Boolean is
      use type Viewer_SyncTeX.Loader.State;
      Path : constant String := To_String (Tab.Source);
      Height : Long_Float := 0.0;
      Status : Viewer_SyncTeX.Loader.State;
      procedure Find_Height is
      begin
         for D of Known loop
            if D.Id = Tab.Id and then D.Document = Info.Version.Document and then D.Page.Index = Tab.Page then
               Height := D.Page.Height;
            end if;
         end loop;
      end Find_Height;
   begin
      if not E.Primary or else Tab.Mapping.Width = 0 or else Info.Pages = 0 or else not On_Canvas then
         return False;
      end if;
      Find_Height;
      Status := Viewer_SyncTeX.Loader.Request (Path);
      if Status /= Viewer_SyncTeX.Loader.Ready or else Height = 0.0 then
         Message := To_Unbounded_String
           (Text (case Status is
                     when Viewer_SyncTeX.Loader.Absent => "synctex_absent",
                     when Viewer_SyncTeX.Loader.Failed => "synctex_failed",
                     when others => "loading"));
         return True;
      end if;
      declare
         P : constant Geometry.Point := Inverse (Tab.Mapping, (Long_Float (Page_X), Long_Float (Y)));
         Line : constant Viewer_SyncTeX.Source :=
           Viewer_SyncTeX.Loader.Inverse (Path, (Tab.Page, P.X, Height - P.Y));
      begin
         if Line.Line = 0 then
            Message := To_Unbounded_String (Text ("synctex_none"));
         else
            Open_Source (Line);
         end if;
      end;
      return True;
   end Source_Click;

   --  The first click of a measurement marks its start, the second its end.
   --  @return True when the click was a measured point.
   function Measure_Click return Boolean is
   begin
      if not Measuring or else Tab.Mapping.Width = 0 or else Info.Pages = 0 or else not On_Canvas then
         return False;
      end if;
      declare
         P : constant Geometry.Point := Inverse (Tab.Mapping, (Long_Float (Page_X), Long_Float (Y)));
      begin
         if Measure_Points = 1 and then Measure_Page = Tab.Page then
            Measure_To := P;
            Measure_Points := 2;
            Message := To_Unbounded_String (Measured);
         else
            Measure_From := P;
            Measure_Page := Tab.Page;
            Measure_Points := 1;
            Message := To_Unbounded_String (Text ("measure_next"));
         end if;
      end;
      return True;
   end Measure_Click;

   --  In crop mode the first click marks one corner of a crop box on the page and the second the other; with
   --  Shift the box is every page's.
   --  @return True when the click was a corner.
   function Crop_Click return Boolean is separate;

   --  The first click of a copy marks one corner, the second the other.
   --  @return True when the click was a corner.
   function Snap_Click return Boolean;
   --  A press on the bottom bar's layout switcher chooses that layout; one on its zoom slider sets the zoom there,
   --  and a drag from it follows the pointer.
   function Slider_Click return Boolean;

   --  Whether a page tool took the click: copying a region, measuring, cropping or a SyncTeX lookup.
   function Page_Tool_Click return Boolean is
     (Slider_Click or else Snap_Click or else Measure_Click or else Crop_Click or else Source_Click);

   --  The zoom where the pointer is along the bottom bar's slider, as the frame drew it.
   procedure Slide (Column : Integer) is
   begin
      Set_Zoom (Viewer_Layout.Slider_Zoom (Column - (Slider_X + Slider_Pad), Slider_Width - 2 * Slider_Pad));
   end Slide;
   function Slider_Click return Boolean is separate;

   function Snap_Click return Boolean is
   begin
      if not Snapping or else Info.Pages = 0 or else not On_Canvas then
         return False;
      elsif Snap_Points = 0 then
         Snap_X := Page_X;
         Snap_Y := Y;
         Snap_Points := 1;
         Message := To_Unbounded_String (Text ("copy_region_next"));
      else
         Snap_Region := (Integer'Min (Snap_X, Page_X), Integer'Min (Snap_Y, Y),
                         Natural'Min (Viewer_Snapshots.Most_Side, Natural'Max (1, abs (Page_X - Snap_X))),
                         Natural'Min (Viewer_Snapshots.Most_Side, Natural'Max (1, abs (Y - Snap_Y))));
         Snap_Points := 2;
         Snapping := False;
         Message := To_Unbounded_String (Text ("copy_region_busy"));
      end if;
      return True;
   end Snap_Click;

   procedure Click is
   begin
      Drag_Text := False;
      if On_Canvas then
         Tab.Thumb_Keys := False;
      end if;
      if In_Info_Pane then
         Click_Controls;
         return;
      elsif Page_Tool_Click then
         return;
      end if;
      Resize_Side := Sidebar and then Info.Pages > 0 and then not Focused and then Y >= 76
        and then abs (X - Side_Width) <= 6;
      if Resize_Side then
         return;
      elsif Sidebar and then Info.Pages > 0 and then not Focused and then X < Side_Width
        and then Y in 76 .. Height - 32
      then
         Click_Sidebar;
      elsif not Click_Page then
         Click_Controls;
      end if;
   end Click;

   procedure Apply_Key (Map : Key_Map) is
   begin
      for Binding of Map loop
         if Binding.Code = Key then
            Execute (Binding.Op);
            return;
         end if;
      end loop;
   end Apply_Key;

   --  Ctrl+Shift+Page Up and Page Down move the current tab.
   procedure Page_Key is
   begin
      if E.Shift then
         Execute (if Key = K.Page_Up then Move_Tab_Left else Move_Tab_Right);
      else
         Apply_Key (Primary_Keys);
      end if;
   end Page_Key;

   procedure Primary_Input is
   begin
      case Key is
         when K.Key_1 .. K.Key_9 =>
            Shortcut (1 + K.Key'Pos (Key) - K.Key'Pos (K.Key_1));
         when K.Tab => Execute (if E.Shift then Previous_Tab else Next_Tab);
         when K.Key_0 => Execute (if E.Shift then Actual_Size else Fit_Page);
         when K.R => Execute (if E.Alt then Reflow_View elsif E.Shift then Rotate_Left else Rotate_Right);
         when K.N => Execute (if E.Shift then New_Window else Add_Note);
         when K.W => Execute (if E.Shift then Close_Window else Close_Tab);
         when K.Page_Up | K.Page_Down => Page_Key;
         when others => Apply_Key (Primary_Keys);
      end case;
   end Primary_Input;

   --  Presentations step pages with clicks and the usual keys, can turn
   --  pages by themselves with A, and end with Esc or F5.
   procedure Presentation_Input is
   begin
      if Key in K.Escape | K.F5 then
         Stop_Presentation;
      elsif E.Click or else Key in K.Space | K.Right | K.Down | K.Page_Down | K.Enter then
         Execute (Next_Page);
      elsif Key in K.Left | K.Up | K.Page_Up | K.Backspace then
         Execute (Previous_Page);
      elsif Key in K.Home | K.Key_End then
         Jump (if Key = K.Home then 1 else Info.Pages);
      elsif Key = K.A then
         Advancing := not Advancing;
         Message := To_Unbounded_String
           (Text ("auto_advance") & "  " & Text (if Advancing then "on_state" else "off_state"));
      else
         return;
      end if;
      Next_Advance := Clock + Seconds (Settings.Advance_Seconds);
   end Presentation_Input;

   --  The wheel over the thumbnails scrolls them a thumbnail a step, and the page stays; a wheel turn carries no
   --  position, so the pointer's last one counts.
   function Scroll_Thumbs return Boolean is separate;

   --  A drag along the zoom slider, with the pointer where it is now, or the wheel over the thumbnails.
   function Slide_Or_Scroll return Boolean is
      Pointer_X : constant Integer := Integer (Long_Float (Win.X) * Scale);
   begin
      if Slider_Held and then Win.Pressed then
         Slide (if RTL then Width - Pointer_X - 1 else Pointer_X);
         return True;
      elsif E.DY /= 0 and then Info_Room > 0
        and then (if RTL then Width - Pointer_X - 1 else Pointer_X) >= Width - Info_Room
      then
         --  The wheel over the information pane scrolls its lines, three a notch; the frame keeps them in range.
         Info_Scroll := Natural'Max (0, Info_Scroll - 3 * (if E.DY > 0 then Integer'Max (1, E.DY / 64)
                                                           else Integer'Min (-1, E.DY / 64)));
         return True;
      end if;
      return Scroll_Thumbs;
   end Slide_Or_Scroll;

   procedure Pan is
   begin
      if Slide_Or_Scroll then
         return;
      end if;
      if Resize_Side and then Win.Pressed then
         Side_Width := Integer'Min (480, Integer'Max (150, Side_Width + Integer
                                    (Long_Float (if RTL then -E.DX else E.DX) * Scale)));
         return;
      end if;
      --  The reflowed text scrolls by rows: an arrow one, the wheel one for every 24 pixels, at least one.
      if Tab.Reflowing then
         declare
            Down : constant Boolean := Key = K.Down or else (Key /= K.Up and then E.DY < 0);
            Rows : constant Natural := (if Key in K.Up | K.Down then 1 else Integer'Max (1, abs E.DY / 24));
         begin
            if Key in K.Up | K.Down or else E.DY /= 0 then
               Tab.Reflow_Top := (if Down then Tab.Reflow_Top + Rows else Integer'Max (0, Tab.Reflow_Top - Rows));
               Win.Dirty := True;
            end if;
         end;
         return;
      end if;
      Tab.X := Tab.X + Scale * Long_Float (E.DX + (case Key is when K.Left => 64, when K.Right => -64,
                                                   when others => 0));
      Tab.Y := Tab.Y + Scale * Long_Float (E.DY + (case Key is when K.Up => 64, when K.Down => -64,
                                                   when others => 0));
      Move_View (App, Tab.Id);
   end Pan;

   --  Esc ends the innermost thing going on: a tool, focus mode, full
   --  screen, and then the viewer.
   --  The command that chose the pen's tool, which puts it down when run again.
   function Pen_Tool return Command is
     (if Pen.Adjusting then Adjust_Drawings
      else (case Pen.Tool is
               when Local.Rectangle => Draw_Rectangle, when Local.Ellipse => Draw_Ellipse,
               when Local.Text_Box => Add_Text_Box, when Local.Line => Draw_Line,
               when Local.Arrow => Draw_Arrow, when Local.Highlighter => Draw_Highlighter,
               when Local.Polygon => Draw_Polygon, when Local.Stamp => Add_Stamp, when others => Draw_Ink));

   procedure Leave is
   begin
      if Sketching then
         Execute (Draw_Signature);
      elsif Signing then
         Signing := False;
         Message := To_Unbounded_String (Text ("signature_off"));
      elsif Linking then
         Linking := False;
         Crop_Points := 0;
         Message := To_Unbounded_String (Text (if Area_For = For_Link then "link_area_off" else "field_area_off"));
      elsif Placing then
         Execute (Stamp_Picture);
      elsif Snapping then
         Execute (Copy_Region);
      elsif Pen.Active then
         Execute (Pen_Tool);
      elsif Measuring then
         Execute (Measure);
      elsif Tab.Reflowing then
         Execute (Reflow_View);
      elsif Focused then
         Execute (Focus);
      elsif not Headless and then W.Full_Screen.Is_Full_Screen (Native) then
         Execute (Full_Screen);
      else
         Execute (Quit);
      end if;
   end Leave;

   procedure Reader_Input is
   begin
      if E.Click then
         Click;
      elsif E.Primary then
         Primary_Input;
      elsif E.DX /= 0 or else E.DY /= 0 or else Key in K.Up | K.Down | K.Left | K.Right then
         Pan;
      else
         case Key is
            when K.Home | K.Key_End =>
               Jump (if Key = K.Home then 1 else Info.Pages);
            when K.Escape => Leave;
            --  As in Files, F6 moves between the panes of a split view; Shift+F6 is focus mode.
            when K.F6 => Execute (if E.Shift then Focus else Switch_Pane);
            when others => Apply_Key (Reader_Keys);
         end case;
      end if;
   end Reader_Input;

   function In_List return Boolean is
     (Sidebar and then not Focused
      and then ((Panel_Mode /= Thumbnails and then Key in K.Up | K.Down | K.Enter)
                or else (Panel_Mode = Thumbnails and then Key = K.Delete)
                or else (Panel_Mode = Thumbnails and then Tab.Thumb_Keys
                         and then Key in K.Up | K.Down | K.Page_Up | K.Page_Down | K.Home | K.Key_End | K.Enter
                                       | K.Escape)));

   procedure Navigate is
   begin
      if Key = K.F3 then
         Execute (if E.Shift then Previous_Match else Next_Match);
      elsif E.Alt and then Key in K.Left | K.Right then
         Execute (if Key = K.Left then Go_Back else Go_Forward);
      elsif E.Alt and then not E.Primary and then Key in K.A .. K.Z then
         Shortcut (10 + K.Key'Pos (Key) - K.Key'Pos (K.A));
      elsif Key = K.F4 then
         Set_Section (if Panel_Mode = Section'Last then Thumbnails else Section'Succ (Panel_Mode));
      elsif In_List then
         Move_Row;
      else
         Reader_Input;
      end if;
   end Navigate;

   --  Shift with an arrow or, without the primary key, Page Up or Page Down extends the selection.
   function Extends_Selection return Boolean is
     (E.Shift and then Info.Pages > 0
      and then (Key in K.Left | K.Right or else (Key in K.Page_Up | K.Page_Down and then not E.Primary)));

   procedure Text_Input is
   begin
      if Key = K.Escape and then Has_Text then
         Cancel_Text (App, Tab.Id, VT.Find);
         Cancel_Text (App, Tab.Id, VT.Select_Range);
         Message := (if R.Scanning then To_Unbounded_String (Text ("search_cancelled")) else Null_Unbounded_String);
         R := (others => <>);
         Drag_Text := False;
      elsif E.Click and then E.Shift and then not Cropping and then not Redacting and then not Placing
        and then Tab.Mapping.Width > 0
        and then Info.Pages > 0
        and then On_Canvas
      then
         Drag_Start := Hit;
         Drag_Text := Drag_Start.Hit;
         if not Drag_Text then
            return;
         end if;
         Select_Text (Drag_Start, Drag_Start);
      elsif Moving_Selection then
         Continue_Drag;
      elsif Extends_Selection then
         Extend_Selection;
      else
         Navigate;
      end if;
   end Text_Input;

   --  With a drawing tool a press on any shown page starts a drawing, drags
   --  extend it and the release keeps it; a text box then asks for its text.
   --  With the adjusting tool a press holds a drawing, drags move or resize
   --  it, the release keeps the change and Delete removes it.
   function Draw_Event return Boolean is
     (Pen.Active and then Info.Pages > 0
      and then ((E.Click and then On_Canvas) or else (Pen.Page /= 0 and then (E.Dragging or else E.Released))
                or else (Pen.Adjusting and then Pen.Chosen > 0 and then Key = K.Delete)
                or else (Pen.Tool = Local.Polygon and then Pen.Page /= 0 and then Key = K.Enter)));

   procedure Draw_Input is separate;

   procedure Page_Input is
   begin
      if Palette then
         Menu_Input;
      elsif Choosing then
         Chooser_Input;
      elsif Info.Password /= None then
         Password_Input;
      elsif Sketching and then Key = K.Enter then
         Finish_Sketch;
      elsif Draw_Event then
         Draw_Input;
      elsif Key = K.Escape and then Info_Room > 0 then
         --  Esc closes the information pane first, before it ends a selection or a search.
         Information := False;
      else
         Text_Input;
      end if;
   end Page_Input;

   --  The toolbar, the tabs and the bottom bar work as ever over the page overview, whose own button closes it;
   --  the rest of the input goes to the overview or the settings panel.
   procedure Pane_Input is
   begin
      if Dialog = Settings_Pane then
         Settings_Key (E);
      elsif not E.Click or else Y in 76 .. Height - 31 then
         Overview_Key (E);
      else
         Dialog := Reading_Page;
         if not (for some I in 1 .. Count => Controls (I).Op = Show_Overview
                   and then X in Controls (I).X .. Controls (I).X + Controls (I).Width - 1
                   and then Y in Controls (I).Y .. Controls (I).Y + Controls (I).Height - 1)
         then
            Page_Input;
         end if;
      end if;
   end Pane_Input;
begin
   if Dialog in Page_Grid | Settings_Pane then
      Pane_Input;
   elsif Dialog /= Reading_Page then
      Handle_Dialog (E);
   elsif Closing or else Exiting or else Queued or else Writing_Action then
      return;
   elsif E.Primary and then Key = K.Q then
      Execute (Quit);
   elsif Length (Address) > 0 then
      Address_Input;
   elsif Searching then
      Search_Input;
   elsif Entering then
      Number_Input;
   elsif Presenting then
      Presentation_Input;
   else
      Page_Input;
   end if;
end Handle;
