separate (Viewer_Desktop.Show)
procedure Split_Command is
   Id : Session_Id;
   Other : Natural := 0;
begin
   if Split then
      Split := False;
      Message := To_Unbounded_String (Text ("split_off"));
      return;
   end if;
   for I in Tabs.all'Range loop
      if I /= Current and then Tabs (I).Id /= 0 and then Other = 0 then
         Other := I;
      end if;
   end loop;
   if Other = 0 then
      Open (App, To_String (Tabs (Current).Source), Id, Status, Again => True);
      for I in Tabs.all'Range loop
         if Status = Success and then Tabs (I).Id = 0 and then Other = 0 then
            Other := I;
            Tabs (I) := (Id => Id, Name => Tabs (Current).Name, Source => Tabs (Current).Source,
                         Layout => Tabs (Current).Layout, Page => Tabs (Current).Page, others => <>);
         end if;
      end loop;
   end if;
   if Other = 0 then
      Message := To_Unbounded_String (Text ("limit"));
      return;
   end if;
   Split := True;
   Left_Tab := Current;
   Right_Tab := Other;
   Win.Dirty := True;
   Message := To_Unbounded_String (Text ("split_on"));
end Split_Command;
