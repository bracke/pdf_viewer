separate (Viewer_Desktop.Show)
procedure Keep_Outline_Title (Title : String) is
   T : View renames Tabs (Current);
   Added : Natural := 0;
begin
   if Title = "" then
      return;
   elsif Intent = Add_Outline_Entry then
      Added := Viewer_Outline_Edits.Add
        (T.Outline_Edit, (if Panel_Mode = Contents and then T.Row <= T.Outline_Edit.Last_Index then T.Row else 0),
         Title, T.Page);
      Message := To_Unbounded_String (Text (if Added > 0 then "outline_entry_added" else "limit"));
   elsif T.Row <= T.Outline_Edit.Last_Index then
      Viewer_Outline_Edits.Rename (T.Outline_Edit, T.Row, Title);
      Message := To_Unbounded_String (Text ("outline_entry_renamed"));
   end if;
   Viewer_Outline_Edits.Show (T.Outline_Edit, T.Panel.Entries);
   if Added > 0 then
      T.Row := Added;
   end if;
   Dialog := Reading_Page;
   Field := Wide.Null_Unbounded_Wide_Wide_String;
   Win.Dirty := True;
end Keep_Outline_Title;
