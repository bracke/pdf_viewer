with Guikit.Segmented;
separate (Viewer_Desktop.Show.Frame.Draw)
procedure Publish is
   use type Viewer_Details.Kind;
   Modal : constant Boolean := Palette or else Choosing or else Searching or else Entering
     or else Dialog /= Reading_Page or else Length (Address) /= 0 or else Info.Password /= None;
   Readable : constant Boolean := Allowed (App, Tab.Id, Accessible_Text);
   Focus : Natural := 1;
   procedure Add_Node
     (Role : Accessibility_Role; Name : String; X, Y, DX, DY : Natural;
      A : Binding := (others => <>); Description : String := ""; Active : Boolean := False;
      Available : Boolean := True; Page_Field : Boolean := False)
   is
   begin
      if Tree.Last_Index = Actions'Length or else X >= Width or else Y >= Height then
         return;
      end if;
      Tree.Append (Accessibility_Node'
        (Role => Role, Name => To_Unbounded_String (Clean (Name)), Description => To_Unbounded_String (Description),
         X => X, Y => Y, Width => Natural'Min (DX, Width - X), Height => Natural'Min (DY, Height - Y),
         Selected => Active, Enabled => Available, others => <>));
      Actions (Tree.Last_Index) := A;
      if not Page_Field and then (Role in Role_Text_Input | Role_Document | Role_Dialog
                                  or else (Active and then Role in Role_Menu_Item | Role_List_Item))
      then
         Focus := Tree.Last_Index;
      end if;
   end Add_Node;
   Offset : Natural := 0;
   --  The bottom bar's layout switcher: a button per layout, the shown one pressed, as Files' view switcher.
   procedure Add_Layouts is
      Segments : constant Guikit.Segmented.Segment_Vectors.Vector := Layout_Segments (Text);
      Cell_X, Cell_W : Natural;
   begin
      if Layout_Width = 0 then
         return;
      end if;
      for M in Mode loop
         Guikit.Segmented.Cell_Bounds (Segments, Layout_X, Layout_Width, 22, Mode'Pos (M) + 1, Cell_X, Cell_W);
         Add_Node (Role_Button, Text (Layout_Key (M)), Cell_X, Height - 30, Cell_W, 30, (Pick_Layout, Mode'Pos (M)),
                   Description => Caption (Switch_Mode), Active => Tab.Layout = M, Available => Enabled (Switch_Mode));
      end loop;
   end Add_Layouts;
   procedure Add_Toolbar is
   begin
      Add_Node (Role_Toolbar, Text ("toolbar"), 0, Toolbar_Top, Width, 40);
      for I in 1 .. Count loop
         declare
            B : Button renames Controls (I);
         begin
            Add_Node (Role_Button,
                      (if B.Op = Zoom_Percent then
                         Caption (B.Op) & Integer'Image (Integer (Tab.Factor * 100.0)) & "%"
                       else Caption (B.Op)), B.X, B.Y, B.Width, B.Height,
                      (Invoke, Command'Pos (B.Op)), Available => Enabled (B.Op),
                      --  A button whose setting is on is pressed, as its box shows.
                      Active => (B.Op = Toggle_Sidebar and then Sidebar) or else (B.Op = Show_Info and then Information)
                                  or else (B.Op = Reload and then Info.Repair_Mode));
         end;
      end loop;
      if Slider_Width > 0 then
         --  The bottom bar's zoom slider, as Files has its own: a button that names the zoom.
         Add_Node (Role_Button, Caption (Zoom_Percent) & Integer'Image (Integer (Tab.Factor * 100.0)) & "%",
                   Slider_X, Height - 30, Slider_Width, 30, (Invoke, Command'Pos (Zoom_Percent)));
      end if;
      Add_Layouts;
      Add_Node (Role_Tab_List, Text ("tabs"), 0, 0, Width, Tab_Bar_Height);
      for I in First_Tab .. Tabs.all'Last loop
         if Tabs (I).Id /= 0 then
            Add_Node (Role_Tab, To_String (Tabs (I).Name), Offset, 0, Tab_Span, Tab_Bar_Height,
                      (Switch_Tab, I), Active => I = Current);
            if I = Current then
               Add_Node (Role_Button, Caption (Close_Tab), Close_Of (Offset).X, Close_Of (Offset).Y,
                         Close_Of (Offset).Size, Close_Of (Offset).Size, (Invoke, Command'Pos (Close_Tab)));
            end if;
            Offset := Offset + Tab_Span;
         end if;
      end loop;
      Add_Node (Role_Button, Caption (Choose), Offset, 0, Tab_Bar_Height, Tab_Bar_Height,
                (Invoke, Command'Pos (Choose)));
   end Add_Toolbar;

   --  Whether a media row of the tab is what plays.
   function Is_Playing (R : Viewer_Details.Row) return Boolean is
     (Play_Slot = Tab.Slot and then R.Clip in 1 .. Tab.Media.Last_Index
      and then Play_Item.Index = Tab.Media (R.Clip).Index
      and then Viewer_Players.State (Player) /= Viewer_Players.Idle);

   --  A media button's name: what pressing it does, and the media's name.
   function Media_Name (R : Viewer_Details.Row) return String is
     (Text (if Is_Playing (R) then "pause_media" else "play_media") & "  " & To_String (R.Field_Name));

   --  What a media button shows: the phase, and the size of the frame drawn, while it plays.
   function Media_Description (R : Viewer_Details.Row) return String is
      Pixels : Guikit.Shared_Bytes.Bytes;
      Frame_Width, Frame_Height : Natural;
   begin
      if not Is_Playing (R) then
         return "";
      end if;
      Viewer_Players.Frame (Player, Pixels, Frame_Width, Frame_Height);
      return Text (case Viewer_Players.State (Player) is
                      when Viewer_Players.Paused => "media_paused",
                      when Viewer_Players.Ended => "media_ended",
                      when Viewer_Players.Failed => "media_failed",
                      when others => "media_playing")
        & (if Frame_Width > 0 then Natural'Image (Frame_Width) & " x" & Natural'Image (Frame_Height) else "");
   end Media_Description;

   --  A link or form field on the shown page, at its place on screen.
   procedure Add_Page_Item (I : Positive; R : Viewer_Details.Row) is
      A : constant Geometry.Point := Forward (Tab.Mapping, R.Bounds.Lower_Left);
      B : constant Geometry.Point := Forward (Tab.Mapping, R.Bounds.Upper_Right);
      L : constant Long_Float := Long_Float'Max (Long_Float (Clip.X), Long_Float'Min (A.X, B.X));
      U : constant Long_Float := Long_Float'Max (Long_Float (Top), Long_Float'Min (A.Y, B.Y));
      Right : constant Long_Float := Long_Float'Min (Long_Float (Clip.X + CW), Long_Float'Max (A.X, B.X));
      Bottom : constant Long_Float := Long_Float'Min (Long_Float (Top + CH), Long_Float'Max (A.Y, B.Y));
   begin
      if Right <= L or else Bottom <= U then
         return;
      elsif R.Category = Viewer_Details.Link then
         Add_Node (Role_Link, Text ("link") & I'Image, Natural (L), Natural (U),
                   Natural (Right - L), Natural (Bottom - U), (Open_Link, I));
      elsif R.Category = Viewer_Details.Media then
         Add_Node (Role_Button, Media_Name (R), Natural (L), Natural (U), Natural (Right - L), Natural (Bottom - U),
                   (Pick_Media, R.Clip), Description => Media_Description (R), Page_Field => True);
      elsif R.Category = Viewer_Details.Attachment then
         Add_Node (Role_Button, Text ("save_attachment") & "  " & To_String (R.Field_Name), Natural (L), Natural (U),
                   Natural (Right - L), Natural (Bottom - U), (Pick_File, I), Page_Field => True);
      else
         Add_Node ((case R.Form_Kind is
                      when Pdflib.Forms.Button => Role_Check_Box,
                      when Pdflib.Forms.Choice => Role_Combo_Box,
                      when others => Role_Text_Input),
                   To_String (R.Field_Name), Natural (L), Natural (U), Natural (Right - L),
                   Natural (Bottom - U), (Fill_Widget, I),
                   Description => (if R.Form_Kind in Pdflib.Forms.Choice then Display_Of (R, Fill_Value (Tab, R))
                                   else Fill_Value (Tab, R)),
                   Page_Field => True);
      end if;
   end Add_Page_Item;

   --  A button over each sound or video placed on the shown page.
   procedure Add_Media is
   begin
      if Tab.Fixed or else Tab.Mapping.Width = 0 then
         return;
      end if;
      for K in 1 .. Tab.Media.Last_Index loop
         if Tab.Media (K).Embedded and then Tab.Media (K).Placed and then Tab.Media (K).Page = Tab.Page then
            Add_Page_Item (K, Viewer_Details.Row'(Category => Viewer_Details.Media, Bounds => Tab.Media (K).Rect,
                                                  Field_Name => Tab.Media (K).Name, Clip => K, others => <>));
         end if;
      end loop;
   end Add_Media;

   procedure Add_Links is
   begin
      if Tab.Panel.Page = Tab.Page and then not Tab.Fixed and then Tab.Mapping.Width > 0 then
         for I in 1 .. Tab.Panel.Entries.Last_Index loop
            if Tab.Panel.Entries (I).Category = Viewer_Details.Link
              or else (Tab.Panel.Entries (I).Category = Viewer_Details.Widget
                       and then Allowed (App, Tab.Id, Fill_Form))
            then
               Add_Page_Item (I, Tab.Panel.Entries (I));
            end if;
         end loop;
      end if;
      Add_Media;
      if not Tab.Fixed and then Tab.Mapping.Width > 0 and then Export_Enabled (Save_Copy) then
         for I in 1 .. Tab.Files.Last_Index loop
            if Tab.Files (I).File > 0 and then Tab.Files (I).File_Page = Tab.Page then
               Add_Page_Item (I, Tab.Files (I));
            end if;
         end loop;
      end if;
   end Add_Links;

   procedure Add_Document is
   begin
      Add_Node (Role_Document, Text ("page") & Tab.Page'Image & " /" & Info.Pages'Image,
                Side, Top, CW, CH, (Read_Document, 0),
                (if not Readable then Text ("no_access")
                 elsif Tab.Spoken_Page = Tab.Page then Text ("reading_order") & ASCII.LF & To_String (Tab.Spoken)
                 else Text ("loading")));
      if Readable and then Allowed (App, Tab.Id, Expose_Selection) and then Length (Reader.Selection.Content) > 0
      then
         Add_Node (Role_Static_Text, Text ("selected_text"), Side, Top, CW, 24,
                   Description => To_String (Reader.Selection.Content), Active => True);
      end if;
   end Add_Document;

   procedure Add_Widgets is
   begin
      if not Modal then
         if not Focused then
            Add_Toolbar;
         end if;
         if Info.Pages > 0 then
            Add_Document;
            Add_Links;
         end if;
         if Side > 0 then
            Add_Node (Role_List, Text (Section_Key), 0, Top, Side, CH);
         end if;
         if Info_Room > 0 then
            Add_Node (Role_Pane, Text ("info_pane"), Width - Info_Room, Top, Info_Room, CH);
         end if;
      elsif not (Palette or else Choosing or else Dialog = Print_Setup) then
         Add_Node (Role_Dialog, Text (if Info.Password /= None then "password"
                   elsif Searching then "find_text" else "title"), 0, Top, Width, CH);
      end if;
   end Add_Widgets;

   procedure Add_Label (L : Text_Command) is
      Y : constant Natural := L.Y;
      S : constant String := To_String (L.Text);
      function Is_Input return Boolean is
        ((Searching and then Y = Search_Top + 5 and then L.X = Search_Places (0).X + 10)
          or else (Entering and then Y = 124)
          or else (Info.Password /= None and then Y = 165)
          or else (Dialog in Edit_Note | Export_Path | Fill_Text | Pick_Input and then Y = 136));
      procedure Add_Field is
      begin
         Add_Node (Role_Text_Input,
                   (if Info.Password /= None then Text ("password")
                    elsif Searching then Text ("find_text")
                    elsif Entering then Text (if Zooming then "zoom_percent" else "go_to")
                    else Text (Field_Hint) & Field_Note),
                   L.X, Y, L.Width, 24,
                   Description => (if Info.Password /= None then ""
                                   elsif Searching then UTF.Encode (Wide.To_Wide_Wide_String (Draft.Query))
                                   else UTF.Encode (Wide.To_Wide_Wide_String (Field))));
      end Add_Field;

      procedure Add_Row is
      begin
         declare
            I : constant Positive := (if Panel_Mode /= Thumbnails then Integer'Max (1, Tab.Row - 4) + (Y - 114) / 28
                                      else Integer'Max (1, Tab.Thumb_Start) + (Y - 114) / Thumb_Row);
         begin
            if I <= Row_Count and then (Panel_Mode /= Thumbnails or else (Y - 114) mod Thumb_Row = Thumb_Edge) then
               Add_Node (Role_List_Item,
                         (if Readable or else Panel_Mode = Thumbnails then S else Text ("no_access")),
                         L.X, Y, L.Width, 24, (Pick, I),
                         Active => (if Panel_Mode /= Thumbnails then I = Tab.Row
                                    else Shown (Tab, I, Row_Count) = Tab.Page));
            else
               Add_Node (Role_Static_Text, S, L.X, Y, L.Width, 24);
            end if;
         end;
      end Add_Row;

      --  The search field's text once, and each option's chip as a button, pressed while the option is on.
      procedure Add_Search_Row is
      begin
         for I in 1 .. 3 loop
            if L.X = Search_Places (I).X + 10 then
               Add_Node (Role_Button, S, Search_Places (I).X, Search_Top, Search_Places (I).Width, Search_H,
                         Active => (case I is when 1 => Draft.Literal, when 2 => Draft.Words,
                                    when others => Draft.Invisible));
            end if;
         end loop;
         if Is_Input then
            Add_Field;
         end if;
      end Add_Search_Row;

      procedure Add_Content is
      begin
         if not Modal and then Info.Pages > 0 and then L.X < Side and then Y >= 114 then
            Add_Row;
         elsif Is_Input then
            Add_Field;
         elsif Y >= Top and then (Modal or else Info.Pages = 0 or else (Tab.Reflowing and then Readable)) then
            --  A reflowed row is the document's text as the reader sees it, so it is read as text.
            Add_Node (Role_Static_Text, S, L.X, Y, L.Width, 24);
         end if;
      end Add_Content;
   begin
      if Y >= Height - 28 then
         Add_Node (Role_Status,
                   (if Info.Pages > 0 and then not Readable and then Length (Message) = 0
                    then Text ("page") & Tab.Page'Image & " /" & Info.Pages'Image else S),
                   L.X, Y, L.Width, 24);
      elsif Info_Room > 0 and then L.X >= Width - Info_Room and then Y >= Top then
         --  A line of the information pane, once: its bold lines are drawn a second time a pixel along.
         if Readable and then L.X = Width - Info_Room + Info_Pad then
            Add_Node (Role_Static_Text, S, L.X, Y, L.Width, 24);
         end if;
      elsif Searching and then Y = Search_Top + 5 and then Dialog = Reading_Page then
         Add_Search_Row;
      elsif Dialog in Mark_List | Recent_List | Trust_List | Bind_Keys | Folder_Hits | Batch_Choice
        and then Y >= 154
      then
         declare
            I : constant Positive := Integer'Max (1, Mark_Index - 4) + (Y - 154) / 28;
         begin
            Add_Node (Role_List_Item, S, L.X, Y, L.Width, 24, (Pick, I), Active => I = Mark_Index);
         end;
      else
         Add_Content;
      end if;
   end Add_Label;

   procedure Deliver is
   begin
      if Access_Focus in 1 .. Tree.Last_Index then
         Focus := Access_Focus;
      end if;
      Tree (Focus).Focused := True;
      if RTL then
         for I in 1 .. Tree.Last_Index loop
            if Actions (I).Kind not in Open_Link | Fill_Widget then
               Tree (I).X := Width - Tree (I).X - Tree (I).Width;
            end if;
         end loop;
      end if;
      if Observe_Tree /= null then
         Observe_Tree (Tree);
      end if;
      if Attached then
         Access_Session.Publish (Window_Key (This), Tree);
         Bridge_Failed :=
           A11y.Hosts.Last_Publish_Status not in A11y.Results.Success | A11y.Results.Accepted_Asynchronous;
      end if;
   end Deliver;

   --  The settings panel's own nodes, as guikit gives them to Files, in place of its labels; the focused field has
   --  the focus.
   procedure Add_Settings is
      Chosen : Natural := 0;
   begin
      for N of Pane_Nodes loop
         Add_Node (N.Role, To_String (N.Name), N.X, N.Y, N.Width, N.Height, Description => To_String (N.Description),
                   Active => N.Selected, Available => N.Enabled);
         if N.Focused then
            Chosen := Tree.Last_Index;
         end if;
      end loop;
      for L of Labels loop
         if L.Y < Pane_Y or else L.X not in Pane_X .. Pane_X + Pane_Width then
            Add_Label (L);
         end if;
      end loop;
      --  The focused one, though a field or the dialog comes after it.
      if Chosen > 0 then
         Focus := Chosen;
      end if;
   end Add_Settings;

   --  The command palette's own nodes, as guikit gives them to Files, each command a menu item that runs it and
   --  is described as in the palette, and the labels outside the palette, such as the bottom bar's.
   procedure Add_Palette is
   begin
      for N of Pane_Nodes loop
         declare
            Name : constant String := To_String (N.Name);
            Op : Natural := 0;
         begin
            if N.Role = Role_List_Item then
               for Row of Command_Rows loop
                  if Row.Label = N.Name then
                     Op := Row.Id;
                     exit;
                  end if;
               end loop;
            end if;
            if N.Role = Role_Dialog then
               Add_Node (Role_Dialog, Text ("commands"), N.X, N.Y, N.Width, N.Height);
            elsif Op > 0 then
               Add_Node (Role_Menu_Item, Name, N.X, N.Y, N.Width, N.Height, (Invoke, Op - 1),
                         Description => To_String (N.Description), Active => N.Selected, Available => N.Enabled);
            else
               Add_Node (N.Role, Name, N.X, N.Y, N.Width, N.Height, Description => To_String (N.Description),
                         Active => N.Selected, Available => N.Enabled);
            end if;
            if N.Focused then
               Focus := Tree.Last_Index;
            end if;
         end;
      end loop;
      for L of Labels loop
         if L.Y not in Pane_Y .. Pane_Y + Pane_Height or else L.X not in Pane_X .. Pane_X + Pane_Width then
            Add_Label (L);
         end if;
      end loop;
   end Add_Palette;

   --  The file chooser, as it drew itself: the dialog, its buttons, headings and name field, and its entries, the
   --  chosen one last so it has the focus. A part's pick number follows the entries', which tells them apart.
   procedure Add_Chooser is
      Row : Natural := 0;
      First : constant Positive := Viewer_Chooser.First (Folder, Chooser_Rows (Width, Height));
   begin
      for I in 1 .. Natural'Min (Pane_Nodes.Last_Index, Chooser_Parts.Last_Index) loop
         declare
            N : constant Accessibility_Node := Pane_Nodes (I);
         begin
            if Chooser_Parts (I) = Entry_Part then
               Row := Row + 1;
               Add_Node (Role_List_Item, To_String (N.Name), N.X, N.Y, N.Width, N.Height, (Pick, First + Row - 1),
                         Active => N.Selected);
            else
               Add_Node (N.Role, To_String (N.Name), N.X, N.Y, N.Width, N.Height,
                         (if Chooser_Parts (I) = Panel_Part then (others => <>)
                          else (Pick, Folder.Names.Last_Index + I)),
                         Description => To_String (N.Description), Available => N.Enabled);
            end if;
         end;
      end loop;
      for L of Labels loop
         if L.Y not in Pane_Y .. Pane_Y + Pane_Height or else L.X not in Pane_X .. Pane_X + Pane_Width then
            Add_Label (L);
         end if;
      end loop;
   end Add_Chooser;

   --  The page overview is a list of its pages, the chosen one focused; its labels are the items' names.
   procedure Add_Overview is
   begin
      Add_Node (Role_List, Text ("show_overview"), 0, 76, Width, Integer'Max (1, Height - 108));
      for Row in 0 .. Grid_Rows - 1 loop
         for Column in 0 .. Grid_Columns - 1 loop
            declare
               Place : constant Positive := (Tab.Grid_Top + Row) * Grid_Columns + Column + 1;
            begin
               if Place <= Info.Pages then
                  Add_Node (Role_List_Item, Text ("page") & Shown (Tab, Place, Info.Pages)'Image,
                            Grid_Left + Column * Grid_Cell, 120 + Row * (Grid_Cell + 6), Grid_Cell, Grid_Cell,
                            (Pick, Place), Active => Place = Tab.Grid_Pick);
                  if Place = Tab.Grid_Pick then
                     Focus := Tree.Last_Index;
                  end if;
               end if;
            end;
         end loop;
      end loop;
      for L of Labels loop
         if L.Y not in 120 .. Height - 33 then
            Add_Label (L);
         end if;
      end loop;
   end Add_Overview;

   procedure Add_Pane is
   begin
      if Dialog = Page_Grid then
         Add_Overview;
      else
         Add_Settings;
      end if;
   end Add_Pane;

begin
   Tree.Clear;
   Published_Tab := Tab.Id;
   if Shells (This).Settings_Only then
      --  The settings window has the pane and nothing else.
      Add_Node (Role_Window, Text ("show_settings"), 0, 0, Width, Height);
   else
      Add_Node (Role_Window, Text ("title"), 0, 0, Width, Height);
      Add_Widgets;
   end if;
   if Dialog in Page_Grid | Settings_Pane | Print_Setup then
      Add_Pane;
   elsif Palette then
      Add_Palette;
   elsif Choosing then
      Add_Chooser;
   else
      for L of Labels loop
         Add_Label (L);
      end loop;
   end if;
   Deliver;
end Publish;
