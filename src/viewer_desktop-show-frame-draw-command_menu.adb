with Guikit.Command_Palette;
with Guikit.Layout;
separate (Viewer_Desktop.Show.Frame.Draw)
procedure Command_Menu is
   package CP renames Guikit.Command_Palette;
   --  Files' line height, which gives its rows of a name over a description.
   Line : constant Positive := Guikit.Layout.Reference_Line_Height;
   Changed : Boolean := False;
   Shades : Rectangle_Command_Vectors.Vector;
   Words : Text_Command_Vectors.Vector;
   Marks : Icon_Command_Vectors.Vector;
begin
   --  The names, descriptions and keys are made when the palette opens, or the language changes; then only what
   --  is enabled.
   if Command_Rows.Is_Empty or else Command_Rows.First_Element.Label /= Text (Command_Key (Choose)) then
      Command_Rows.Clear;
      Changed := True;
      for C in Choose .. Quit loop
         declare
            Keys : constant String := Shortcut_Text (C, Settings.Bindings);
         begin
            --  The command's own name and its keys are searched too, as in Files, so typing a shortcut finds it.
            Command_Rows.Append (CP.Command'(Id => Command'Pos (C) + 1,
                                             Identifier => To_Unbounded_String (C'Image & ASCII.HT & Keys),
                                             Label => To_Unbounded_String (Text (Command_Key (C))),
                                             Description => To_Unbounded_String (Text (Command_Key (C) & "_desc")),
                                             Shortcut => To_Unbounded_String (Keys),
                                             Enabled => Enabled (C), Icon => CP.No_Icon));
         end;
      end loop;
   else
      for Row of Command_Rows loop
         if Row.Enabled /= Enabled (Command'Val (Row.Id - 1)) then
            Row.Enabled := not Row.Enabled;
            Changed := True;
         end if;
      end loop;
   end if;
   CP.Set_Configuration (Command_List, (Line_Height => Line, Show_Icons => False, Show_Shortcuts => True,
                                        Overlay => True, Wrap_Selection => True, Filter => True,
                                        Placeholder => Null_Unbounded_String,
                                        Empty_State => To_Unbounded_String (Text ("no_matches")),
                                        Title => To_Unbounded_String (Text ("commands")),
                                        Close_Label => To_Unbounded_String (Text ("close_settings")),
                                        Hidden => False));
   if Changed or else CP.Result_Count (Command_List) = 0 then
      CP.Set_Commands (Command_List, Command_Rows);
   end if;
   if CP.Selected_Index (Command_List) = 0 then
      CP.Select_First (Command_List);
   end if;
   --  Where Files puts its palette: four fifths of the window each way, centred, a line below the top, over the
   --  window as it is.
   Pane_Width := Width * 8 / 10;
   Pane_Height := Height * 8 / 10;
   Pane_X := (Width - Pane_Width) / 2;
   Pane_Y := Natural'Min (Line, Height - Pane_Height);
   CP.Build_Frame (Command_List, Pane_X, Pane_Y, Pane_Width, Pane_Height, Width, Height, True, -1, -1,
                   Shades, Words, Marks, Pane_Nodes);
   Front.Append (Shades);
   Front_Labels.Append (Words);
end Command_Menu;
