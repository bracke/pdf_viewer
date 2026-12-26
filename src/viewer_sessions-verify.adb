separate (Viewer_Sessions)
procedure Verify
  (App : in out Controller; Id : Session_Id; Anchors : Viewer_Signatures.Anchor_Lists.Vector;
   Result : out Pdflib.Status; System_Trust : Boolean := False; Online : Boolean := False)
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
        and then A.Verifying and then (A.Online or else not Online)
      then
         Result := Success;
         return;
      end if;
   end loop;
   J := new Work;
   J.Verifying := True;
   J.Anchors := Anchors;
   J.System_Trust := System_Trust;
   J.Online := Online;
   J.Background := True;
   --  Online, the fetched data is kept in the trust store, and one more fetch may be in flight.
   J.Charge := 1_048_576 + (if Online then Viewer_Signatures.Most_Fetched_Bytes + Viewer_Revocation.Most_Bytes else 0);
   J.Version := Info.Version;
   J.Owner := App.Data.List (Find (App.Data, Id)).Owner;
   J.Owner.References := J.Owner.References + 1;
   Submit (App.Data, J, Result);
end Verify;
