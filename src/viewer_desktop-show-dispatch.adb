separate (Viewer_Desktop.Show)
procedure Dispatch (Index : Natural; Kind : A11y.Hosts.Request_Kind) is
   T : View renames Tabs (Current);
   --  The Nth breadcrumb of the chooser's path bar, as the last frame drew it, opens its folder.
   procedure Open_Crumb (N : Positive) is
      Seen : Natural := 0;
   begin
      for Node of Pane_Nodes loop
         if Guikit.Draw."=" (Node.Role, Guikit.Draw.Role_Button) then
            Seen := Seen + 1;
            if Seen = N and then Kind = A11y.Hosts.Activate_Request then
               Browse (To_String (Node.Description));
               return;
            end if;
         end if;
      end loop;
   end Open_Crumb;
   procedure Pick_Item (A : Binding) is
   begin
      if Dialog in Mark_List | Recent_List | Trust_List | Bind_Keys then
         Mark_Index := A.Index;
      elsif Choosing and then A.Index > Folder.Names.Last_Index then
         Open_Crumb (A.Index - Folder.Names.Last_Index);
         return;
      elsif Choosing then
         Folder.Selected := A.Index;
      elsif Dialog = Page_Grid then
         T.Grid_Pick := A.Index;
      else
         Pick_Row (A.Index, Kind = A11y.Hosts.Activate_Request or else Panel_Mode = Thumbnails);
         return;
      end if;
      if Kind = A11y.Hosts.Activate_Request and then Dialog /= Bind_Keys then
         Handle ((Key => K.Enter, others => <>));
      end if;
   end Pick_Item;
   --  A link or form field on the shown page.
   procedure Page_Item (A : Binding) is
   begin
      if Kind /= A11y.Hosts.Activate_Request or else T.Panel.Page /= T.Page
        or else A.Index > T.Panel.Entries.Last_Index
      then
         return;
      elsif A.Kind = Open_Link then
         Follow (T.Panel.Entries (A.Index).Target);
      elsif Allowed (App, T.Id, Fill_Form) then
         Change_Field (T, T.Panel.Entries (A.Index));
      end if;
   end Page_Item;
   --  A file pinned to the shown page: ask where to save it.
   procedure Pick_Pin (A : Binding) is
   begin
      if Kind = A11y.Hosts.Activate_Request and then A.Index <= T.Files.Last_Index
        and then T.Files (A.Index).File > 0 and then Export_Enabled (Save_Copy)
      then
         Save_File (T.Files (A.Index).File, To_String (T.Files (A.Index).Field_Name));
      end if;
   end Pick_Pin;
   --  A pinned file, a media clip or a cell of the bottom bar's layout switcher: save the file, press the clip, or
   --  change the layout until it is that cell's.
   procedure Pick_Other (A : Binding) is
   begin
      case A.Kind is
         when Pick_File =>
            Pick_Pin (A);
         when Pick_Media =>
            if Kind = A11y.Hosts.Activate_Request and then A.Index > 0 then
               Press_Media (A.Index);
            end if;
         when others =>
            for Step in Mode loop
               exit when Kind /= A11y.Hosts.Activate_Request or else T.Layout = Mode'Val (A.Index);
               Execute (Switch_Mode);
            end loop;
      end case;
   end Pick_Other;
   procedure Apply (A : Binding) is
   begin
      case A.Kind is
         when Invoke =>
            if Kind = A11y.Hosts.Activate_Request then
               Palette := False;
               Execute (Command'Val (A.Index));
            end if;
         when Switch_Tab =>
            if Tabs (A.Index).Id /= 0 then
               Select_Tab (A.Index);
            end if;
         when Open_Link | Fill_Widget =>
            Page_Item (A);
         when Pick_File | Pick_Media | Pick_Layout =>
            Pick_Other (A);
         when Pick =>
            Pick_Item (A);
         when Read_Document =>
            if Kind = A11y.Hosts.Select_Request then
               Execute (Select_Page);
            end if;
         when Passive => null;
      end case;
   end Apply;
begin
   if Queued or else Writing_Action or else Closing or else Exiting then
      return;
   end if;
   if Published_Tab /= T.Id or else Index not in 1 .. Tree.Last_Index or else not Tree (Index).Enabled then
      return;
   end if;
   declare
      A : constant Binding := Actions (Index);
   begin
      --  An activation can replace the entire tree. Never transfer its
      --  numeric node index to the next dialog or tab.
      Access_Focus := (if Kind = A11y.Hosts.Focus_Request then Index else 0);
      Win.Dirty := True;
      if Kind = A11y.Hosts.Focus_Request then
         if A.Kind = Invoke and then Palette then
            Pick_Command (Command_List, Command'Val (A.Index));
         end if;
         return;
      end if;
      Apply (A);
   end;
end Dispatch;
