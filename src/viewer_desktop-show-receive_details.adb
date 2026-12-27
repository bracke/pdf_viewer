separate (Viewer_Desktop.Show)
procedure Receive_Details (Version : Stamp; Value : Viewer_Details.Panel) is
begin
   for T of Tabs.all loop
      if T.Id = Version.Id and then T.Page = Value.Page then
         T.Panel := Value;
         if T.Outline_Edited then
            Viewer_Outline_Edits.Show (T.Outline_Edit, T.Panel.Entries);
         end if;
         T.Panel.Entries.Prepend_Vector (T.Files);
         T.Panel.Entries.Prepend_Vector (T.Signatures);
         if Panel_Mode not in Results | Marks | Changes then
            T.Row := 1;
         end if;
         Win.Dirty := True;
      end if;
   end loop;
end Receive_Details;
