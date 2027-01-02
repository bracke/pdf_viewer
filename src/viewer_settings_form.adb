with Ada.Characters.Handling;
with Ada.Strings.Unbounded;
with Guikit.Draw;
with Viewer_Archival;
package body Viewer_Settings_Form is
   use Ada.Strings.Unbounded;
   package Panel renames Guikit.Settings_Panel;
   package Config renames Viewer_Settings;

   --  An Integer's image without its leading space.
   function Image (Value : Integer) return String is
      S : constant String := Value'Image;
   begin
      return (if S (S'First) = ' ' then S (S'First + 1 .. S'Last) else S);
   end Image;
   function Lower (S : String) return String renames Ada.Characters.Handling.To_Lower;
   function State (On : Boolean) return String is (if On then "true" else "false");
   --  The pen's colours, by their palette slot, and its widths in points.
   Colors : constant array (0 .. 5) of access constant String :=
     [new String'("mark_amber"), new String'("mark_green"), new String'("mark_blue"), new String'("mark_pink"),
      new String'("mark_red"), new String'("mark_black")];
   Widths : constant array (1 .. 4) of Positive := [1, 2, 4, 8];
   --  The resolutions page images may be saved at.
   Resolutions : constant array (1 .. 4) of Positive := [72, 150, 300, 600];
   --  The resolutions smaller copies scale pictures down to, and their JPEG qualities.
   Shrinks : constant array (1 .. 5) of Positive := [72, 96, 150, 200, 300];
   Qualities : constant array (1 .. 3) of Positive := [50, 75, 90];
   Layouts : constant array (0 .. 3) of access constant String :=
     [new String'("single"), new String'("spread"), new String'("continuous"), new String'("continuous_spread")];

   function Fields
     (Settings : Viewer_Settings.Config; Text : not null access function (Key : String) return String)
      return Guikit.Settings_Panel.Field_Vectors.Vector
   is
      Result : Panel.Field_Vectors.Vector;
      procedure Section (Label : String) is
      begin
         Result.Append (Panel.Field'(Kind => Panel.Section, Label => To_Unbounded_String (Text (Label)), others => <>));
      end Section;
      procedure Switch_Field (Key, Label : String; On : Boolean) is
      begin
         Result.Append (Panel.Field'(Key => To_Unbounded_String (Key), Label => To_Unbounded_String (Text (Label)),
                         Kind => Panel.Toggle, Value => To_Unbounded_String (State (On)), others => <>));
      end Switch_Field;
      --  A choice whose options are added after, by Option.
      procedure Choice (Key, Label, Value : String; Kind : Panel.Field_Kind := Panel.Choice) is
      begin
         Result.Append (Panel.Field'(Key => To_Unbounded_String (Key), Label => To_Unbounded_String (Text (Label)),
                         Kind => Kind, Value => To_Unbounded_String (Value), others => <>));
      end Choice;
      procedure Option (Value, Label : String) is
         Last : Panel.Field renames Result (Result.Last_Index);
      begin
         Last.Option_Values.Append (To_Unbounded_String (Value));
         Last.Option_Labels.Append (To_Unbounded_String (Label));
      end Option;
   begin
      Section ("settings_appearance");
      Choice (Theme_Key, "settings_theme", Settings.Theme'Image);
      for Theme in Guikit.Draw.Theme_Kind loop
         Option (Theme'Image, Text (Lower (Theme'Image)));
      end loop;
      Choice (Language_Key, "settings_language", Settings.Locale'Image, Panel.Dropdown);
      for Locale in Config.Language loop
         Option (Locale'Image, Text (Lower (Locale'Image)));
      end loop;
      Choice (Layout_Key, "settings_layout", Image (Settings.Mode));
      for I in Layouts'Range loop
         Option (Image (I), Text (Layouts (I).all));
      end loop;
      Switch_Field (Dark_Key, "toggle_dark", Settings.Dark_Pages);
      Switch_Field (Cover_Key, "toggle_cover", Settings.Separate_Cover);
      Section ("settings_reading");
      Switch_Field (Reload_Key, "toggle_reload", Settings.Auto_Reload);
      Switch_Field (Restore_Key, "settings_restore", Settings.Restore_Session);
      Result.Append (Panel.Field'(Key => To_Unbounded_String (Advance_Key),
                      Label => To_Unbounded_String (Text ("settings_advance")), Kind => Panel.Number,
                      Value => To_Unbounded_String (Image (Settings.Advance_Seconds)),
                      Min => 1, Max => 3600, others => <>));
      Result.Append (Panel.Field'(Key => To_Unbounded_String (Editor_Key),
                      Label => To_Unbounded_String (Text ("settings_editor")), Kind => Panel.Text,
                      Value => Settings.Source_Editor,
                      Help => To_Unbounded_String (Text ("settings_editor_help")), others => <>));
      Section ("settings_drawing");
      Choice (Color_Key, "settings_pen_color", Image (Settings.Pen_Color));
      for I in Colors'Range loop
         Option (Image (I), Text (Colors (I).all));
      end loop;
      Choice (Width_Key, "settings_pen_width", Image (Settings.Pen_Width));
      for W of Widths loop
         Option (Image (W), Image (W) & " pt");
      end loop;
      Result.Append (Panel.Field'(Key => To_Unbounded_String (Signature_Key),
                      Label => To_Unbounded_String (Text ("settings_signature")), Kind => Panel.Text,
                      Value => Settings.Signature_Picture,
                      Help => To_Unbounded_String (Text ("settings_signature_help")), others => <>));
      Result.Append (Panel.Field'(Key => To_Unbounded_String (Opacity_Key),
                      Label => To_Unbounded_String (Text ("settings_signature_opacity")), Kind => Panel.Number,
                      Value => To_Unbounded_String (Image (Settings.Signature_Opacity)),
                      Min => 5, Max => 100, others => <>));
      Section ("settings_export");
      Choice (DPI_Key, "settings_image_dpi", Image (Settings.Image_DPI));
      for R of Resolutions loop
         Option (Image (R), Image (R) & " dpi");
      end loop;
      Choice (Archival_Key, "settings_archival_level", Image (Settings.Archival_Level));
      for P in Viewer_Archival.Levels'Range loop
         Option (Image (P), Viewer_Archival.Name_Of (Viewer_Archival.Level_Of (P)));
      end loop;
      Choice (Shrink_Key, "settings_picture_resolution", Image (Settings.Picture_Resolution));
      for R of Shrinks loop
         Option (Image (R), Image (R) & " ppi");
      end loop;
      Choice (Quality_Key, "settings_picture_quality", Image (Settings.Picture_Quality));
      Option ("50", Text ("quality_low"));
      Option ("75", Text ("quality_medium"));
      Option ("90", Text ("quality_high"));
      Section ("settings_signatures");
      Switch_Field (Trust_Key, "toggle_system_trust", Settings.System_Trust);
      Switch_Field (Revocation_Key, "toggle_auto_revocation", Settings.Auto_Revocation);
      return Result;
   end Fields;

   function Is_Switch (Key : String) return Boolean is
     (Key = Dark_Key or else Key = Cover_Key or else Key = Reload_Key or else Key = Restore_Key
      or else Key = Trust_Key or else Key = Revocation_Key);

   function Switch (Settings : Viewer_Settings.Config; Key : String) return Boolean is
     (if Key = Dark_Key then Settings.Dark_Pages elsif Key = Cover_Key then Settings.Separate_Cover
      elsif Key = Reload_Key then Settings.Auto_Reload elsif Key = Restore_Key then Settings.Restore_Session
      elsif Key = Trust_Key then Settings.System_Trust else Settings.Auto_Revocation);

   --  The number Value names, or -1 when it names none.
   function Number (Value : String) return Integer is
   begin
      return Integer'Value (Value);
   exception
      --  AQ: what a text field holds is not checked by the panel; a value that is no number changes nothing.
      when Constraint_Error => return -1;
   end Number;

   --  A theme or language chosen by its name.
   procedure Apply_Name (Settings : in out Viewer_Settings.Config; Key, Value : String) is
   begin
      for Theme in Guikit.Draw.Theme_Kind loop
         if Key = Theme_Key and then Theme'Image = Value then
            Settings.Theme := Theme;
         end if;
      end loop;
      for Locale in Config.Language loop
         if Key = Language_Key and then Locale'Image = Value then
            Settings.Locale := Locale;
         end if;
      end loop;
   end Apply_Name;

   function Apply (Settings : in out Viewer_Settings.Config; Key, Value : String) return Boolean is
      N : constant Integer := (if Key = Editor_Key or else Key = Signature_Key then -1 else Number (Value));
      Before : constant Viewer_Settings.Config := Settings;
      use type Viewer_Settings.Config;
   begin
      if Key = Theme_Key or else Key = Language_Key then
         Apply_Name (Settings, Key, Value);
      elsif Key = Layout_Key and then N in Layouts'Range then
         Settings.Mode := N;
      elsif Key = Advance_Key and then N in 1 .. 3600 then
         Settings.Advance_Seconds := N;
      elsif Key = Color_Key and then N in Colors'Range then
         Settings.Pen_Color := N;
      elsif Key = Width_Key and then (for some W of Widths => W = N) then
         Settings.Pen_Width := N;
      elsif Key = DPI_Key and then (for some R of Resolutions => R = N) then
         Settings.Image_DPI := N;
      elsif Key = Shrink_Key and then (for some R of Shrinks => R = N) then
         Settings.Picture_Resolution := N;
      elsif Key = Quality_Key and then (for some Q of Qualities => Q = N) then
         Settings.Picture_Quality := N;
      elsif Key = Archival_Key and then N in Viewer_Archival.Levels'Range then
         Settings.Archival_Level := N;
      elsif Key = Opacity_Key and then N in 5 .. 100 then
         Settings.Signature_Opacity := N;
      elsif Key = Signature_Key and then Value'Length <= Viewer_Settings.Longest_Signature then
         Settings.Signature_Picture := To_Unbounded_String (Value);
      elsif Key = Editor_Key and then Value'Length <= Longest_Editor then
         Settings.Source_Editor := To_Unbounded_String (Value);
      end if;
      return Settings /= Before;
   end Apply;
end Viewer_Settings_Form;
