separate (Viewer_Desktop.Show.Save_Into_Source)
procedure Save_Pages is
   D : Local.Snapshot renames States (T.Slot).Data;
   Kept : constant Pdflib.Page_Copies.Choice_Vectors.Vector :=
     Viewer_Page_Copies.Kept (T.Order, Inspect (App, T.Id).Pages, T.Left_Out, T.Blanks);
begin
   Dialog := Reading_Page;
   if Kept.Is_Empty then
      Message := To_Unbounded_String (Text ("page_list_invalid"));
   else
      Pending_Write := (Kind => Write_Pages_In_Place, Slot => T.Slot, Page => T.Page, Choices => Kept,
                        Crops => T.Crops, Outline => T.Outline_Edit, Outline_Edited => T.Outline_Edited,
                        Source => T.Source, Target => T.Source, Data => D, others => <>);
      Queued := True;
   end if;
end Save_Pages;
