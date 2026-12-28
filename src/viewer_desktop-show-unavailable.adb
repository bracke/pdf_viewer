separate (Viewer_Desktop.Show)
procedure Unavailable (Version : Stamp; Page : Positive; Panel : Boolean) is
begin
   if Panel then
      Receive_Details (Version, (Page => Page, Partial => True, others => <>));
   else
      Thumbs (Thumb_Slot (Version, Page)) := (Version, Page, others => <>);
   end if;
   Win.Dirty := True;
end Unavailable;
