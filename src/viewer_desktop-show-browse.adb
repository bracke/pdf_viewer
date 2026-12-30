separate (Viewer_Desktop.Show)
procedure Browse (Path : String; Visit : Boolean := False) is
begin
   if not Browsing and then Browser_Window = 0 then
      if Visit then
         Viewer_Chooser.Visit (Folder);
      end if;
      Folder.Nav.Typed := Null_Unbounded_String;
      Browser.Start (Path);
      Choosing := True;
      Browsing := True;
      Browser_Window := This;
   end if;
end Browse;
