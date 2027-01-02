with Guikit.Draw;
with Guikit.Settings_Panel;
with Viewer_Settings_Form;
separate (State_Checks)
procedure Check_Settings_Form is
   package Form renames Viewer_Settings_Form;
   package Panel renames Guikit.Settings_Panel;
   use type Panel.Field_Kind;
   use type Guikit.Draw.Theme_Kind, Settings.Language;
   function Same (Key : String) return String is (Key);
   Prefs : Settings.Config;
   Fields : constant Panel.Field_Vectors.Vector := Form.Fields (Prefs, Same'Access);
   function Field (Key : String) return Panel.Field is
   begin
      for F of Fields loop
         if To_String (F.Key) = Key then
            return F;
         end if;
      end loop;
      raise Program_Error with Key;
   end Field;
   Sections : Natural := 0;
   --  Whether Apply takes Value for Key as Expected says.
   procedure Takes (Key, Value : String; Expected : Boolean) is
   begin
      Assert (Form.Apply (Prefs, Key, Value) = Expected,
              Key & " = " & Value & (if Expected then " applied" else " refused"));
   end Takes;
   --  Values outside a field's own are refused; those inside go into the preferences.
   procedure Check_Apply is
   begin
      Takes (Form.Theme_Key, "PURPLE", False);
      Takes (Form.Layout_Key, "4", False);
      Takes (Form.Advance_Key, "0", False);
      Takes (Form.Advance_Key, "ten", False);
      Takes (Form.Width_Key, "3", False);
      Takes (Form.DPI_Key, "123", False);
      Takes (Form.Archival_Key, "9", False);
      Takes (Form.Shrink_Key, "151", False);
      Takes (Form.Quality_Key, "76", False);
      Takes (Form.Dark_Key, "true", False);
      Takes ("unknown", "1", False);
      Takes (Form.Editor_Key, [1 .. Form.Longest_Editor + 1 => 'x'], False);
      Takes (Form.Theme_Key, "THEME_LIGHT", True);
      Takes (Form.Layout_Key, "3", True);
      Takes (Form.Advance_Key, "60", True);
      Takes (Form.Width_Key, "8", True);
      Takes (Form.DPI_Key, "300", True);
      Takes (Form.Archival_Key, "1", True);
      Takes (Form.Shrink_Key, "96", True);
      Takes (Form.Quality_Key, "90", True);
      Takes (Form.Color_Key, "0", True);
      Takes (Form.Language_Key, "DANISH", True);
      Takes (Form.Editor_Key, "ed %l", True);
      Assert (Prefs.Theme = Guikit.Draw.Theme_Light, "theme applied");
      Assert (Prefs.Mode = 3, "layout applied");
      Assert (Prefs.Advance_Seconds = 60, "seconds applied");
      Assert (Prefs.Pen_Width = 8, "pen width applied");
      Assert (Prefs.Image_DPI = 300, "image resolution applied");
      Assert (Prefs.Archival_Level = 1, "PDF/A level applied");
      Assert (Prefs.Picture_Resolution = 96 and then Prefs.Picture_Quality = 90, "picture settings applied");
      Assert (Prefs.Pen_Color = 0, "pen colour applied");
      Assert (Prefs.Locale = Settings.Danish, "language applied");
      Assert (To_String (Prefs.Source_Editor) = "ed %l", "editor applied");
   end Check_Apply;
begin
   for F of Fields loop
      Sections := Sections + (if F.Kind = Panel.Section then 1 else 0);
   end loop;
   Assert (Sections = 5 and then Fields.First_Element.Kind = Panel.Section, "five settings sections");
   Assert (To_String (Field (Form.Theme_Key).Value) = "THEME_DARK"
           and then Field (Form.Theme_Key).Option_Values.Last_Index = 3, "theme field");
   Assert (Field (Form.Language_Key).Kind = Panel.Dropdown
           and then Field (Form.Language_Key).Option_Values.Last_Index = 17, "language dropdown");
   Assert (Field (Form.Advance_Key).Kind = Panel.Number and then To_String (Field (Form.Advance_Key).Value) = "10"
           and then Field (Form.Advance_Key).Max = 3600, "seconds per page field");
   Assert (Field (Form.Editor_Key).Kind = Panel.Text and then Field (Form.Width_Key).Option_Values.Last_Index = 4,
           "editor and pen width fields");
   Assert (To_String (Field (Form.Archival_Key).Value) = "4"
           and then Field (Form.Archival_Key).Option_Values.Last_Index = 8,
           "PDF/A level field, PDF/A-2b unless chosen");
   Assert (To_String (Field (Form.Shrink_Key).Value) = "150"
           and then Field (Form.Shrink_Key).Option_Values.Last_Index = 5
           and then To_String (Field (Form.Quality_Key).Value) = "75"
           and then Field (Form.Quality_Key).Option_Values.Last_Index = 3,
           "picture fields, 150 ppi and 75 unless chosen");
   Assert (Form.Is_Switch (Form.Dark_Key) and then not Form.Switch (Prefs, Form.Dark_Key)
           and then Form.Switch (Prefs, Form.Reload_Key) and then not Form.Is_Switch (Form.Theme_Key), "switches");
   Check_Apply;
end Check_Settings_Form;
