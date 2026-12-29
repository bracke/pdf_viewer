with Guikit.Layout;
separate (Viewer_Desktop.Show.Frame.Draw)
procedure Settings_Rows is
   Shades : Rectangle_Command_Vectors.Vector;
   Words : Text_Command_Vectors.Vector;
   Pointer_X : constant Integer := Integer (Long_Float (Win.X) * Scale);
   --  Where guikit lays out Files' settings pane: centred across the window, below the toolbar.
   Pane : constant Guikit.Layout.Settings_Pane_Layout :=
     Guikit.Layout.Calculate_Settings_Pane_Layout (Width, Height, Toolbar_Top + 40, 24);
begin
   --  As Files shows its settings: over the whole window, which a backdrop dims behind the pane.
   Settings_X := Pane.X;
   Settings_Y := Pane.Y;
   Settings_Width := Pane.Width;
   Settings_Height := Pane.Height;
   Front.Append (Rectangle_Command'(X => 0, Y => 0, Width => Width, Height => Height,
                                   Color => Modal_Backdrop_Color));
   Guikit.Settings_Panel.Build_Frame
     (P => Settings_Form, Region_X => Settings_X, Region_Y => Settings_Y,
      Region_Width => Settings_Width, Region_Height => Settings_Height,
      Clip_Width => Width, Clip_Height => Height, Focused => True,
      Hover_X => (if not Win.Inside then -1 elsif RTL then Width - Pointer_X - 1 else Pointer_X),
      Hover_Y => (if Win.Inside then Integer (Long_Float (Win.Y) * Scale) else -1),
      Rectangles => Shades, Text => Words, Accessibility => Settings_Nodes);
   Front.Append (Shades);
   Front_Labels.Append (Words);
end Settings_Rows;
