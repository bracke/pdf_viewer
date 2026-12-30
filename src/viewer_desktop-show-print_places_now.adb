with Guikit.Layout;
separate (Viewer_Desktop.Show)
--  The print dialog's places in the current window, sized to its labels and buttons in the current language.
function Print_Places_Now return Print_Places is
   Cell : constant Positive := Guikit.Layout.Caret_Advance_Width (Print_Line);
   Widest : Natural := 0;
begin
   for Key of Print_Keys loop
      Widest := Natural'Max (Widest, Guikit.Layout.Label_Pixel_Width (Bare (Text (Key.all)), Cell));
   end loop;
   return Print_Layout (Width, Height, (if Focused then 0 else 76), Widest,
                        Guikit.Layout.Button_Width (Text ("print_document"), Print_Line),
                        Guikit.Layout.Button_Width (Text ("cancel"), Print_Line));
end Print_Places_Now;
