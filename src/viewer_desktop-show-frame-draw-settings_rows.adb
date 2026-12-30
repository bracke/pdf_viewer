with Guikit.Layout;
separate (Viewer_Desktop.Show.Frame.Draw)
procedure Settings_Rows is
   Shades : Rectangle_Command_Vectors.Vector;
   Words : Text_Command_Vectors.Vector;
   Pointer_X : constant Integer := Integer (Long_Float (Win.X) * Scale);
   --  Where guikit lays out Files' settings pane: centred across the window, below the toolbar.
   Pane : constant Guikit.Layout.Settings_Pane_Layout :=
     Guikit.Layout.Calculate_Settings_Pane_Layout (Width, Height, Toolbar_Top + 40, 24);
   Own : constant Boolean := Shells (This).Settings_Only;
begin
   --  In the settings window the pane is the whole window, as in Files; elsewhere it is over the window, which a
   --  backdrop dims behind it.
   Pane_X := (if Own then 0 else Pane.X);
   Pane_Y := (if Own then 0 else Pane.Y);
   Pane_Width := (if Own then Width else Pane.Width);
   Pane_Height := (if Own then Height else Pane.Height);
   if not Own then
      Front.Append (Rectangle_Command'(X => 0, Y => 0, Width => Width, Height => Height,
                                      Color => Modal_Backdrop_Color));
   end if;
   Guikit.Settings_Panel.Build_Frame
     (P => Settings_Form, Region_X => Pane_X, Region_Y => Pane_Y,
      Region_Width => Pane_Width, Region_Height => Pane_Height,
      Clip_Width => Width, Clip_Height => Height, Focused => True,
      Hover_X => (if not Win.Inside then -1 elsif RTL then Width - Pointer_X - 1 else Pointer_X),
      Hover_Y => (if Win.Inside then Integer (Long_Float (Win.Y) * Scale) else -1),
      Rectangles => Shades, Text => Words, Accessibility => Pane_Nodes);
   Front.Append (Shades);
   Front_Labels.Append (Words);
end Settings_Rows;
