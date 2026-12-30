with Guikit.Input;
with Guikit.Layout;
separate (Viewer_Desktop.Show)
procedure Settings_Key (E : Event) is
   package Panel renames Guikit.Settings_Panel;
   package Form renames Viewer_Settings_Form;
   use type Panel.Change_Kind, Panel.Field_Kind;
   Key : constant K.Key := E.Key;
   Code : constant Guikit.Input.Key_Code := Glfw.Input.Keys.Codes.To_Key_Code (Key);
   Mods : constant Guikit.Input.Modifier_Set :=
     [Guikit.Input.Control_Key => E.Primary, Guikit.Input.Shift_Key => E.Shift, Guikit.Input.Alt_Key => E.Alt,
      others => False];
   Page_X : constant Integer := Integer (Long_Float (E.X) * Scale);
   X : constant Integer := (if RTL then Width - Page_X - 1 else Page_X);
   Y : constant Integer := Integer (Long_Float (E.Y) * Scale);

   --  Closing the pane closes the settings window, as in Files.
   procedure Leave is
   begin
      Panel.Close_List (Settings_Form);
      if Shells (This).Settings_Only then
         Close_Window;
      else
         Dialog := Reading_Page;
      end if;
   end Leave;

   --  The layout of the current tab follows the one chosen, as Switch_Mode turns it.
   procedure Follow_Layout is
      Chosen : constant Natural := Settings.Mode;
   begin
      if Tabs (Current).Id /= 0 then
         for Turn in 1 .. 4 loop
            exit when Mode'Pos (Tabs (Current).Layout) = Chosen;
            Execute (Switch_Mode);
         end loop;
      end if;
      Settings.Mode := Chosen;
   end Follow_Layout;

   --  A switch goes as its command turns it, so what depends on it follows; reopening the last session has
   --  no command.
   procedure Turn (Name : String; On : Boolean) is
   begin
      if On = Form.Switch (Settings, Name) then
         return;
      elsif Name = Form.Restore_Key then
         Settings.Restore_Session := On;
         Settings_Dirty := Can_Write and then Settings.Writable;
      else
         Execute (if Name = Form.Dark_Key then Toggle_Dark elsif Name = Form.Cover_Key then Toggle_Cover
                  elsif Name = Form.Reload_Key then Toggle_Reload
                  elsif Name = Form.Trust_Key then Toggle_System_Trust else Toggle_Auto_Revocation);
      end if;
   end Turn;

   --  What the panel reports is in force at once, and saved, as in Files.
   procedure Take is
      Change : constant Panel.Change := Panel.Take_Change (Settings_Form);
      Name : constant String := To_String (Change.Key);
      Value : constant String := To_String (Change.Value);
   begin
      if Change.Kind /= Panel.Value_Changed then
         return;
      elsif Form.Is_Switch (Name) then
         Turn (Name, Value = "true");
      elsif Form.Apply (Settings, Name, Value) then
         Settings_Dirty := Can_Write and then Settings.Writable;
         if Name = Form.Language_Key then
            Language;
         elsif Name = Form.Layout_Key then
            Follow_Layout;
         end if;
         Pen.Color := Settings.Pen_Color;
         Pen.Width := Settings.Pen_Width;
      end if;
      Refresh_Settings;
      --  Every window shows what changed.
      for S of Shells loop
         if S.Live then
            S.Shell.Dirty := True;
         end if;
      end loop;
   end Take;

   --  The source editor's field: the viewer's own editing, on the field's value and caret.
   procedure Edit_Text is
      Value : constant String := Panel.Focused_Value (Settings_Form);
      Before : constant String := Value (Value'First .. Value'First + Panel.Focused_Caret (Settings_Form) - 1);
   begin
      Field := Wide.To_Unbounded_Wide_Wide_String (UTF.Decode (Value));
      Caret := UTF.Decode (Before)'Length;
      Origin := Caret;
      Edit (Field, E, Form.Longest_Editor);
      declare
         Edited : constant Wide_Wide_String := Wide.To_Wide_Wide_String (Field);
         Head : constant String :=
           UTF.Encode (Edited (Edited'First .. Edited'First + Natural'Min (Caret, Edited'Length) - 1));
      begin
         Panel.Set_Focused_Value (Settings_Form, UTF.Encode (Edited));
         Panel.Set_Focused_Caret (Settings_Form, Head'Length);
      end;
      Take;
   end Edit_Text;

   procedure Click is
      Close : constant Guikit.Layout.Close_Button_Layout :=
        Guikit.Layout.Panel_Close_Button (Pane_X, Pane_Y, Pane_Width,
                                          Pane_Height, 24);
   begin
      if Close.Visible and then X in Close.X .. Close.X + Close.Width - 1
        and then Y in Close.Y .. Close.Y + Close.Width - 1
      then
         Leave;
      elsif X in Pane_X .. Pane_X + Pane_Width - 1
        and then Y in Pane_Y .. Pane_Y + Pane_Height - 1
      then
         if Panel.Click (Settings_Form, X, Y) then
            Take;
         end if;
      else
         --  A click outside the panel closes it, as in Files.
         Leave;
      end if;
   end Click;
   --  A key or a typed character: an open list's first, then the source editor's field, then the panel's.
   procedure Key_Input is
      Text_Field : constant Boolean := Panel.Focused_Kind (Settings_Form) = Panel.Text;
   begin
      if Panel.Handle_List_Key (Settings_Form, Code, Mods) then
         Take;
      elsif Panel.List_Is_Open (Settings_Form) and then E.Char >= ' ' then
         Panel.Type_Text (Settings_Form, UTF.Encode ([1 => E.Char]));
      elsif Text_Field and then Key not in K.Up | K.Down | K.Tab | K.Enter
        and then (E.Char >= ' ' or else Key /= K.Unknown)
      then
         Edit_Text;
      elsif Key /= K.Unknown and then Panel.Handle_Key (Settings_Form, Code, Mods) then
         Take;
      end if;
   end Key_Input;
begin
   if E.Click then
      Click;
   elsif E.DY /= 0 and then Key = K.Unknown then
      Panel.Scroll (Settings_Form, -E.DY / 64);
   elsif Key = K.Escape and then Panel.List_Is_Open (Settings_Form) then
      Panel.Close_List (Settings_Form);
   elsif Key = K.Escape then
      Leave;
   else
      Key_Input;
   end if;
end Settings_Key;
