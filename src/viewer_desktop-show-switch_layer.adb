separate (Viewer_Desktop.Show)
procedure Switch_Layer (Index : Positive) is
   use type Pdflib.Optional_Content.Layer_Id;
   T : View renames Tabs (Current);
   Changed : Boolean;
begin
   if Index > T.Layers.Last_Index or else T.Layers (Index).Layer = 0 then
      return;
   elsif T.Layers (Index).Locked then
      Message := To_Unbounded_String (Text ("layer_locked_message"));
      return;
   end if;
   Viewer_Layers.Toggle (T.Layers, Index, Changed);
   if not Changed then
      return;
   end if;
   Choose_Layers (App, T.Id, Viewer_Layers.Choices (T.Layers));
   --  Pages, thumbnails and the reflowed text built with the old choices are built again.
   Viewer_Images.Retire (Pictures, T.Id);
   Thumbs := [others => <>];
   T.Reflow_Ready := False;
   T.Reflow_Page := 0;
   Show_Layers (T);
   Message := To_Unbounded_String
     (Text ("layer") & "  " & To_String (T.Layers (Index).Name) & "  "
      & Text (if T.Layers (Index).On then "on_state" else "off_state"));
end Switch_Layer;
