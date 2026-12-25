separate (Viewer_Desktop.Show)
procedure Follow (Target : Navigation.Link_Target) is
   use type Navigation.Target_Kind;
begin
   if Target.Kind = Navigation.Internal_Destination and then Target.Destination.Valid then
      Jump (Target.Destination.Page, Target.Destination);
   elsif Target.Kind = Navigation.External_URI and then Target.URI_Is_ASCII
     and then Viewer_Details.Web (To_String (Target.URI))
   then
      Address := Target.URI;
      Address_Shown := False;
   else
      Message := To_Unbounded_String (Text ("blocked"));
   end if;
end Follow;
