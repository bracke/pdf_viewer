separate (Viewer_Desktop.Show)
procedure Jump (Page : Natural; Destination : Navigation.Destination := (others => <>)) is
   T : View renames Tabs (Current);
   Info : constant Snapshot := Inspect (App, T.Id);
begin
   if Page not in 1 .. Info.Pages then
      Message := To_Unbounded_String (Text ("bad_page"));
      return;
   end if;
   Message := Null_Unbounded_String;
   Push (T.Past, Here (T));
   T.Future.Count := 0;
   T.Page := Page;
   T.X := 0.0;
   T.Y := 0.0;
   T.Pinned := False;
   T.Failed := False;
   T.Warnings := Diagnostics.No_Flags;
   if Destination.Valid then
      case Destination.Mode is
         when Navigation.Fit => T.Sizing := Whole;
         when Navigation.Fit_H =>
            T.Sizing := Across;
            if Destination.Top.Present then
               Message := To_Unbounded_String (Text ("page_only"));
            end if;
         when Navigation.XYZ =>
            if Destination.Zoom.Present and then Destination.Zoom.Value in Zoom then
               T.Factor := Destination.Zoom.Value;
               T.Sizing := Free;
            end if;
            if Destination.Has_Point then
               T.Anchor_Point := Destination.Point;
               T.Target := (Long_Float (if Sidebar and then not RTL then Side_Width + 8 else 8), 84.0);
               T.Pinned := True;
            else
               Message := To_Unbounded_String (Text ("page_only"));
            end if;
         when others =>
            T.Sizing := Whole;
            Message := To_Unbounded_String (Text ("page_only"));
      end case;
   end if;
   Move_View (App, T.Id);
   Win.Dirty := True;
end Jump;
