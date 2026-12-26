separate (Viewer_Desktop.Show)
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
