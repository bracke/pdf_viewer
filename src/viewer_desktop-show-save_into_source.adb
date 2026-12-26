separate (Viewer_Desktop.Show)
procedure Save_Into_Source is
   T : View renames Tabs (Current);
   Path : constant String := To_String (T.Source);
begin
   if not Agreed_Sources.Contains (Path) then
      Agreed_Sources.Append (Path);
   end if;
   Pending_Write := (Kind => Write_In_Place, Slot => T.Slot, Page => T.Page, Fills => Fill_List (T),
                     Source => T.Source, Target => T.Source, Data => States (T.Slot).Data,
                     Permitted => Allowed (App, T.Id, Export_Text), others => <>);
   Queued := True;
   Dialog := Reading_Page;
end Save_Into_Source;
