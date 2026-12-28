separate (Viewer_Desktop.Show)
procedure Refresh_Settings is
   Look : Guikit.Settings_Panel.Configuration;
begin
   Look.Line_Height := 24;
   Look.Title := To_Unbounded_String (Text ("show_settings"));
   Look.Switch_Tooltip := To_Unbounded_String (Text ("settings_tabs_hint"));
   Look.Close_Label := To_Unbounded_String (Text ("close_settings"));
   Look.Status := Message;
   Guikit.Settings_Panel.Set_Configuration (Settings_Form, Look);
   Guikit.Settings_Panel.Set_Fields (Settings_Form, Viewer_Settings_Form.Fields (Settings, Text));
end Refresh_Settings;
