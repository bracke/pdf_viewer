separate (Viewer_Desktop.Show)
procedure Move_Thumb (From, To : Positive) is
   Tab : View renames Tabs (Current);
   Count : constant Natural := Inspect (App, Tab.Id).Pages;
begin
   if From = To or else From > Count or else To > Count then
      return;
   elsif not Arranged (Tab, Count) then
      Tab.Order.Clear;
      for P in 1 .. Count loop
         Tab.Order.Append (Pdflib.Page_Copies.Page_Choice'(Source => 1, Page => P, Turn => 0, others => <>));
      end loop;
   end if;
   declare
      Item : constant Pdflib.Page_Copies.Page_Choice := Tab.Order (From);
   begin
      Tab.Order.Delete (From);
      Tab.Order.Insert (To, Item);
   end;
   for T of Thumbs loop
      if T.Version.Id = Tab.Id then
         T := (others => <>);
      end if;
   end loop;
   Message := To_Unbounded_String (Text ("pages_moved"));
   Win.Dirty := True;
end Move_Thumb;
