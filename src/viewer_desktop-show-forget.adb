separate (Viewer_Desktop.Show)
procedure Forget (Tab : in out View) is
begin
   for T of Thumbs loop
      if T.Version.Id = Tab.Id then
         T := (others => <>);
      end if;
   end loop;
   --  Before the slot is cleared, or the check below could never match and the tab's media would play on.
   if Tab.Slot /= 0 and then Tab.Slot = Play_Slot then
      Viewer_Players.Stop (Player);
      Play_Slot := 0;
   end if;
   Tab.Slot := 0;
   Tab.Restored := False;
   Tab.Spoken := Null_Unbounded_String;
   Tab.Spoken_Page := 0;
   Tab.Reflow_Page := 0;
   Tab.Reflow_Ready := False;
   Tab.Reflow := (others => <>);
   Tab.Reader := (others => <>);
   Tab.Panel := (others => <>);
   Tab.Fills.Clear;
   Tab.Signatures.Clear;
   Tab.Files.Clear;
   Tab.Changes.Clear;
   Tab.Compared := Null_Unbounded_String;
   Tab.Media.Clear;
   Tab.Layers.Clear;
   Tab.Layers_Document := 0;
   Tab.Signed_Document := 0;
   Tab.Past.Count := 0;
   Tab.Future.Count := 0;
   Viewer_Images.Retire (Pictures, Tab.Id);
end Forget;
