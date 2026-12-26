separate (Viewer_Desktop.Show)
procedure Print_Work (Request : in out Transfer) is
begin
   if Request.Kind = List_Printers then
      Viewer_Printing.Find_Printers (Request.Printers, Request.Other);
      Request.Result := Local.Ready;
   elsif Request.Permitted then
      Request.Result := Viewer_Printing.Print
        (Request.Data, To_String (Request.Source), Request.Job, Request.Fills, To_String (Request.Target));
   else
      Request.Result := Local.Refused;
   end if;
end Print_Work;
