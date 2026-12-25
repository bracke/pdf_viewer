separate (Viewer_Sessions)
procedure Describe
  (App : in out Controller; Id : Session_Id; Page : Positive; Result : out Pdflib.Status;
   Details : Boolean := False) is
   Info : constant Snapshot := Inspect (App, Id);
   J : Job;
begin
   Result := Invalid_State;
   if not Allowed (App, Id, Read_Page) or else Page > Info.Pages then
      return;
   end if;
   for A of App.Data.Active loop
      if A /= null and then A.Version = Info.Version and then A.Describing and then A.Page = Page
        and then (not Details or else A.Full)
      then
         Result := Success;
         return;
      end if;
   end loop;
   J := new Work;
   J.Describing := True;
   J.Full := Details;
   J.Background := Details;
   J.Charge := (if Details then 1_048_576 else 0);
   J.Page := Page;
   J.Version := Info.Version;
   J.Owner := App.Data.List (Find (App.Data, Id)).Owner;
   J.Owner.References := J.Owner.References + 1;
   Submit (App.Data, J, Result);
end Describe;
