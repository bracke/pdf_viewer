separate (Viewer_Desktop.Show.Frame.Draw)
procedure Settings_Rows is
   Shades : Rectangle_Command_Vectors.Vector;
   Words : Text_Command_Vectors.Vector;
   Pointer_X : constant Integer := Integer (Long_Float (Win.X) * Scale);
begin
   --  Files' settings pane, in the content area below the tabs and above the status line.
   Settings_X := Side + 12;
   Settings_Y := 84;
   Settings_Width := Natural'Min (CW, 760);
   Settings_Height := Natural'Max (120, Height - 84 - 40);
   Guikit.Settings_Panel.Build_Frame
     (P => Settings_Form, Region_X => Settings_X, Region_Y => Settings_Y,
      Region_Width => Settings_Width, Region_Height => Settings_Height,
      Clip_Width => Width, Clip_Height => Height, Focused => True,
      Hover_X => (if not Win.Inside then -1 elsif RTL then Width - Pointer_X - 1 else Pointer_X),
      Hover_Y => (if Win.Inside then Integer (Long_Float (Win.Y) * Scale) else -1),
      Rectangles => Shades, Text => Words, Accessibility => Settings_Nodes);
   Background.Append (Shades);
   Labels.Append (Words);
end Settings_Rows;
