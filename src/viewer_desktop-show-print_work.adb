with Viewer_Accessibility;
with Viewer_Folder_Search;
with Viewer_Archival;
separate (Viewer_Desktop.Show)
procedure Print_Work (Request : in out Transfer) is
begin
   if Request.Kind = Media_Job then
      Request.Result :=
        (if not Request.Permitted then Local.Refused
         else Viewer_Media.Preparing.Prepare (To_String (Request.Source), Request.Data.Digest, Request.Data.Repair,
                                              Request.Clip, Request.Media));
   elsif Request.Kind = Compare_Job then
      Request.Result :=
        (if not Request.Permitted then Local.Refused
         else Viewer_Compare.Compare (To_String (Request.Source), Request.Data.Digest, Request.Data.Repair,
                                      To_String (Request.Other), Request.Changes, Request.Complete));
   elsif Request.Kind = Archival_Job then
      Request.Result := Viewer_Archival.Check
        (To_String (Request.Source), Request.Data.Digest, Request.Data.Repair,
         Hostkit.Resources.Beside_Executable ("share/fonts/urw-base35"), Request.Archive, Request.Part);
   elsif Request.Kind = Accessibility_Job then
      Request.Result := Viewer_Accessibility.Check
        (To_String (Request.Source), Request.Data.Digest, Request.Data.Repair, Request.Access_Found);
   elsif Request.Kind = Figures_Job then
      Request.Result := Viewer_Accessibility.Figures
        (To_String (Request.Source), Request.Data.Digest, Request.Data.Repair, Request.Figures_Found,
         Request.Old);
   elsif Request.Kind = Folder_Search_Job then
      Request.Searched := Viewer_Folder_Search.Search
        (To_String (Request.Other), To_String (Request.Target), Request.Hits, Request.Covered);
      Request.Result := Local.Ready;
   elsif Request.Kind = List_Printers then
      Viewer_Printing.Find_Printers (Request.Printers, Request.Other);
      Request.Result := Local.Ready;
   elsif Request.Permitted then
      Request.Result := Viewer_Printing.Print
        (Request.Data, To_String (Request.Source), Request.Job, Request.Fills, To_String (Request.Target),
         Layers => Request.Layers);
   else
      Request.Result := Local.Refused;
   end if;
end Print_Work;
