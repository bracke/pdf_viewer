separate (Viewer_Sessions)
procedure Verify
  (App : in out Controller; Id : Session_Id; Anchors : Viewer_Signatures.Anchor_Lists.Vector;
   Result : out Pdflib.Status)
is
   Info : constant Snapshot := Inspect (App, Id);
   J : Job;
begin
   Result := Invalid_State;
   if not Allowed (App, Id, Read_Page) then
      return;
   end if;
   for A of App.Data.Active loop
      if A /= null and then A.Version.Id = Id and then A.Version.Document = Info.Version.Document
        and then A.Verifying
      then
         Result := Success;
         return;
      end if;
   end loop;
   J := new Work;
   J.Verifying := True;
   J.Anchors := Anchors;
   J.Background := True;
   J.Charge := 1_048_576;
   J.Version := Info.Version;
   J.Owner := App.Data.List (Find (App.Data, Id)).Owner;
   J.Owner.References := J.Owner.References + 1;
   Submit (App.Data, J, Result);
end Verify;
