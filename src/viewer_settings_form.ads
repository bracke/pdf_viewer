with Guikit.Settings_Panel;
with Viewer_Settings;
--  The settings panel's fields, as Files builds its settings pane: guikit's settings panel shows them in
--  sections, one tab each, and reports a change by its field's key. This unit only maps the preferences to
--  fields and a change's value back to the preferences; what a change does beyond that is the desktop's.
package Viewer_Settings_Form is
   --  The keys of the fields, as a change reports them.
   Theme_Key : constant String := "theme";
   Language_Key : constant String := "language";
   Dark_Key : constant String := "dark_pages";
   Layout_Key : constant String := "layout";
   Cover_Key : constant String := "separate_cover";
   Reload_Key : constant String := "auto_reload";
   Restore_Key : constant String := "restore_session";
   Advance_Key : constant String := "advance_seconds";
   Editor_Key : constant String := "source_editor";
   Color_Key : constant String := "pen_color";
   Width_Key : constant String := "pen_width";
   Signature_Key : constant String := "signature_picture";
   Opacity_Key : constant String := "signature_opacity";
   DPI_Key : constant String := "image_dpi";
   Archival_Key : constant String := "archival_level";
   Shrink_Key : constant String := "picture_resolution";
   Quality_Key : constant String := "picture_quality";
   Trust_Key : constant String := "system_trust";
   Revocation_Key : constant String := "auto_revocation";
   --  The longest source editor command the panel takes, in bytes of UTF-8.
   Longest_Editor : constant := 512;
   --  The fields showing Settings, their labels translated by Text.
   --  @param Settings The preferences shown.
   --  @param Text The interface text of a catalog key.
   --  @return The sections and their fields.
   function Fields
     (Settings : Viewer_Settings.Config; Text : not null access function (Key : String) return String)
      return Guikit.Settings_Panel.Field_Vectors.Vector;
   --  Whether Key names a field that switches a setting on or off.
   --  @param Key A field's key.
   --  @return True for the switches.
   function Is_Switch (Key : String) return Boolean;
   --  A switch's state in Settings.
   --  @param Settings The preferences.
   --  @param Key A switch's key.
   --  @return Whether it is on.
   function Switch (Settings : Viewer_Settings.Config; Key : String) return Boolean
     with Pre => Is_Switch (Key);
   --  Put a changed field's value into Settings. A switch, a value out of its range or an unknown key changes
   --  nothing.
   --  @param Settings The preferences changed.
   --  @param Key The field's key.
   --  @param Value The field's new value, as the panel reports it.
   --  @return Whether Settings changed.
   function Apply (Settings : in out Viewer_Settings.Config; Key, Value : String) return Boolean;
end Viewer_Settings_Form;
