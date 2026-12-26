separate (Viewer_Desktop.Show)
procedure Service_Accessibility is
   Id : Guikit.Accessibility.Window_Id;
   Request : A11y.Hosts.Request;
   T : View renames Tabs (Current);
   function Handle_Focused return W.Window_Reference is
     (W.Window (Shells (Focus_Window).Shell.all)'Unchecked_Access);
   --  Answer a request in the window it names, which is current while it is answered.
   procedure Answer is
      Back : constant Positive := This;
   begin
      if Natural (Id) in Shells'Range and then Shells (Natural (Id)).Live
        and then not Shells (Natural (Id)).Doomed
      then
         Switch_To (Natural (Id));
         Dispatch (Request.Node, Request.Kind);
         Switch_To (Back);
      end if;
   end Answer;
begin
   if Attached then
      Access_Session.Service;
      Access_Session.Set_Active
        (if W.Focused (Handle_Focused) then Window_Key (Focus_Window) else Guikit.Accessibility.No_Window);
      for I in 1 .. 32 loop
         exit when (for some S of Shells => S.Live and then S.Shell.Dirty)
           or else not Access_Session.Next_Request (Id, Request);
         Answer;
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
