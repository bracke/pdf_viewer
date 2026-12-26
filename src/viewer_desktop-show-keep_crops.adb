separate (Viewer_Desktop.Show)
procedure Keep_Crops is
   T : View renames Tabs (Current);
begin
   if Has_State and then Local.Put_Crops (States (T.Slot).Data, Viewer_Page_Copies.Runs (T.Crops)) then
      States (T.Slot).Due := Time_First;
   elsif Has_State then
      Message := To_Unbounded_String (Text ("crops_not_kept"));
   end if;
end Keep_Crops;
