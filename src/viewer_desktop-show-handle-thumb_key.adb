separate (Viewer_Desktop.Show.Handle)
procedure Thumb_Key is
   Place : constant Positive := Place_Of (Tab, Tab.Page, Info.Pages);
   Next : constant Integer :=
     (case Key is
         when K.Up => Place - 1, when K.Down => Place + 1,
         when K.Page_Up => Place - Thumb_Rows, when K.Page_Down => Place + Thumb_Rows,
         when K.Home => 1, when others => Info.Pages);
begin
   if Key in K.Enter | K.Escape then
      Tab.Thumb_Keys := False;
   else
      Jump (Shown (Tab, Integer'Max (1, Integer'Min (Info.Pages, Next)), Info.Pages));
   end if;
end Thumb_Key;
