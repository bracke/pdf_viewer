separate (Viewer_Desktop.Show)
procedure Press_Media (Number : Positive) is
   T : View renames Tabs (Current);
begin
   if Number <= T.Media.Last_Index and then Play_Slot = T.Slot and then Play_Item.Index = T.Media (Number).Index
     and then Viewer_Players.State (Player) /= Viewer_Players.Idle
   then
      Viewer_Players.Toggle (Player);
      Win.Dirty := True;
   else
      Play_Clip (Number);
   end if;
end Press_Media;
