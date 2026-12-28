separate (Viewer_Desktop.Show.Handle)
function Scroll_Thumbs return Boolean is
   Pointer_X : constant Integer := Integer (Long_Float (Win.X) * Scale);
   Steps : constant Integer := (if E.DY > 0 then Integer'Max (1, E.DY / 64) else Integer'Min (-1, E.DY / 64));
begin
   if E.DY = 0 or else Win.Pressed or else not Sidebar or else Panel_Mode /= Thumbnails or else Focused
     or else Info.Pages = 0 or else (if RTL then Width - Pointer_X - 1 else Pointer_X) not in 0 .. Side_Width - 1
     or else Integer (Long_Float (Win.Y) * Scale) < 76
   then
      return False;
   end if;
   Tab.Thumb_Start := Integer'Max (1, Integer'Min (Integer'Max (1, Info.Pages - Thumb_Rows + 1),
                                                   Integer'Max (1, Tab.Thumb_Start) - Steps));
   Tab.Thumb_Seen := Tab.Page;
   return True;
end Scroll_Thumbs;
