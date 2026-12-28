separate (Viewer_Desktop.Show.Save_Into_Source)
procedure Save_Pages is
   D : Local.Snapshot renames States (T.Slot).Data;
   Kept : constant Pdflib.Page_Copies.Choice_Vectors.Vector :=
     Viewer_Page_Copies.Kept (T.Order, Inspect (App, T.Id).Pages, T.Left_Out);
begin
   Dialog := Reading_Page;
   if not D.Entries.Is_Empty or else not D.Fields.Is_Empty or else not D.Changes.Is_Empty
     or else not T.Fills.Is_Empty
   then
      --  Marks, values and changes not yet in the file would lose their pages when the pages are numbered again.
      Message := To_Unbounded_String (Text ("pages_in_place_marks"));
   elsif Kept.Is_Empty then
      Message := To_Unbounded_String (Text ("page_list_invalid"));
   else
      Pending_Write := (Kind => Write_Pages_In_Place, Slot => T.Slot, Page => T.Page, Choices => Kept,
                        Crops => T.Crops, Outline => T.Outline_Edit, Outline_Edited => T.Outline_Edited,
                        Source => T.Source, Target => T.Source, Data => D, others => <>);
      Queued := True;
   end if;
end Save_Pages;
