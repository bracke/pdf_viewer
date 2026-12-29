separate (Viewer_Desktop.Show.Frame.Draw)
--  The tab bar along the window's top, as Files draws its own: the tabs side by side, each with its document's
--  name, then a button that opens another document in a tab of its own. The shown tab takes the toolbar's
--  colour and opens onto it; the others have a colour between it and the bar's, a hovered one nearer its own,
--  and a line under them. A line ends each tab, and the shown or a hovered one has a close button.
procedure Tab_Strip is
   Light : constant Boolean := Settings.Theme = Theme_Light;
   Bar_Fill : constant Render_Color := (if Light then Border_Color else Hover_Color);
   Tab_Fill : constant Render_Color := (if Light then Hover_Color else Pane_Color);
   Hovered_Fill : constant Render_Color := (if Light then Pane_Color else Main_Color);

   procedure Draw_Tab (T : View) is
      Shown : constant Boolean := T.Id = Tab.Id;
      Hovered : constant Boolean := Under_Pointer (Cursor, 0, Tab_Span, Tab_Bar_Height);
      Close : constant Close_Place := Close_Of (Cursor);
   begin
      if Shown then
         Rect (Cursor, 0, Tab_Span, Tab_Bar_Height, Toolbar_Color);
      else
         Rect (Cursor, 0, Tab_Span, Tab_Bar_Height - 1, (if Hovered then Hovered_Fill else Tab_Fill));
      end if;
      Rect (Cursor + Tab_Span - 1, 0, 1, Tab_Bar_Height - 1, Border_Color);
      Label (Cursor + Tab_Inset, 5, Close.X - Cursor - 2 * Tab_Inset, To_String (T.Name),
             (if Shown then Text_Color else Muted_Text_Color));
      if Shown or else Hovered then
         Guikit.Widgets.Draw_Close_Button
           (Background, Labels, Width, Height, Close.X, Close.Y, Close.Size, Close.Size, 22,
            Hovered => Under_Pointer (Close.X, Close.Y, Close.Size, Close.Size),
            Pressed => Win.Pressed and then Under_Pointer (Close.X, Close.Y, Close.Size, Close.Size));
      end if;
   end Draw_Tab;
begin
   Rect (0, 0, Width, Tab_Bar_Height, Bar_Fill);
   Rect (0, Tab_Bar_Height - 1, Width, 1, Border_Color);
   Cursor := 0;
   for T of Tabs (First_Tab .. Tabs.all'Last) loop
      exit when Cursor + Tab_Span > Width;
      if T.Id /= 0 then
         Draw_Tab (T);
         Cursor := Cursor + Tab_Span;
      end if;
   end loop;
   --  The New Tab button: a plus, with a fill while hovered or pressed.
   if Cursor + Tab_Bar_Height <= Width then
      if Under_Pointer (Cursor, 0, Tab_Bar_Height, Tab_Bar_Height) then
         Rect (Cursor, 0, Tab_Bar_Height, Tab_Bar_Height - 1, (if Win.Pressed then Pressed_Color else Tab_Fill));
      end if;
      Rect (Cursor + 9, 15, 14, 2, Text_Color);
      Rect (Cursor + 15, 9, 2, 14, Text_Color);
   end if;
end Tab_Strip;
