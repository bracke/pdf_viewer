separate (Viewer_Desktop.Show)
procedure Receive_Layers (Version : Stamp; Value : Viewer_Layers.Lists.Vector; Partial : Boolean) is
begin
   for I in Tabs.all'Range loop
      if Tabs (I).Id = Version.Id and then Tabs (I).Signed_Document = Version.Document then
         declare
            T : View renames Tabs (I);
         begin
            --  A check run again for the same version keeps what the user switched.
            if T.Layers_Document /= Version.Document or else T.Layers.Is_Empty then
               T.Layers := Value;
               T.Layers_Document := Version.Document;
            end if;
            Show_Layers (T, Partial);
            if I = Current and then not Value.Is_Empty then
               Message := To_Unbounded_String (Text ("layers_found"));
            end if;
         end;
      end if;
   end loop;
end Receive_Layers;
