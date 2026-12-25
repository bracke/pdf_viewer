separate (Viewer_Sessions)
procedure Remember (S : State_Access; J : Job) is
   Slot : Positive := 1;
   Seen : Boolean := False;
begin
   if J.Cached then
      return;
   end if;
   S.Clock := S.Clock + 1;
   if not J.Reuse then
      for I in S.Lists'Range loop
         if S.Lists (I) /= null and then S.Lists (I).Key = J.Content_Item.Key then
            Seen := True;
            exit;
         elsif S.Lists (I) = null or else (S.Lists (Slot) /= null and then S.Lists (I).Age < S.Lists (Slot).Age) then
            Slot := I;
         end if;
      end loop;
      if not Seen then
         Drop (S.Lists (Slot));
         S.Lists (Slot) := J.Content_Item;
         J.Content_Item.Refs := J.Content_Item.Refs + 1;
         J.Content_Item.Age := S.Clock;
      end if;
   end if;
   Slot := 1;
   for I in S.Tiles'Range loop
      if S.Tiles (I) = null or else (S.Tiles (Slot) /= null and then S.Tiles (I).Age < S.Tiles (Slot).Age) then
         Slot := I;
      end if;
   end loop;
   Drop (S.Tiles (Slot));
   S.Tiles (Slot) := J.Tile;
   J.Tile.Refs := J.Tile.Refs + 1;
   J.Tile.Age := S.Clock;
end Remember;
