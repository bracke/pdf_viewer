separate (Viewer_Desktop.Show)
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
