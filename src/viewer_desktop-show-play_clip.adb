separate (Viewer_Desktop.Show)
procedure Play_Clip (Number : Positive) is
   T : View renames Tabs (Current);
begin
   if Number > T.Media.Last_Index or else not T.Media (Number).Embedded then
      Message := To_Unbounded_String (Text ("media_external"));
   elsif not Has_State or else Queued then
      Message := To_Unbounded_String (Text ("limit"));
   else
      Pending_Write := (Kind => Media_Job, Slot => T.Slot, Source => T.Source, Data => States (T.Slot).Data,
                        Clip => T.Media (Number), Permitted => Allowed (App, T.Id, Read_Page), others => <>);
      Queued := True;
      Message := To_Unbounded_String (Text ("media_loading"));
   end if;
end Play_Clip;
