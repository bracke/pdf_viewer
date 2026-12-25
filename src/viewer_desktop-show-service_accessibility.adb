separate (Viewer_Desktop.Show)
procedure Service_Accessibility is
   Id : Guikit.Accessibility.Window_Id;
   Request : A11y.Hosts.Request;
   T : View renames Tabs (Current);
begin
   if Attached then
      Access_Session.Service;
      Access_Session.Set_Active (if W.Focused (Native) then 1 else Guikit.Accessibility.No_Window);
      for I in 1 .. 32 loop
         exit when Win.Dirty or else not Access_Session.Next_Request (Id, Request);
         if Id = 1 then
            Dispatch (Request.Node, Request.Kind);
         end if;
      end loop;
   end if;
   if (Observe_Tree /= null or else (Attached and then A11y.Hosts.Listening))
     and then Allowed (App, T.Id, Accessible_Text) and then T.Spoken_Page /= T.Page
   then
      Request_Text (App, T.Id, (Kind => VT.Read_Aloud, First => (Page => T.Page, others => <>),
                    Last => (Page => T.Page, Position => 0, others => <>), others => <>), Status);
      if Status = Success then
         T.Spoken_Page := T.Page;
         T.Spoken := To_Unbounded_String (Text ("loading"));
      end if;
   end if;
end Service_Accessibility;
