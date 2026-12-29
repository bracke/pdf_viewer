separate (Viewer_Desktop.Show.Frame.Draw)
procedure Toolbar is
   --  A box with a one-pixel border.
   procedure Box (X, Y, DX, DY : Natural; Fill, Edge : Render_Color) is
   begin
      Rect (X, Y, DX, DY, Fill);
      Rect (X, Y, DX, 1, Edge);
      Rect (X, Y + DY - 1, DX, 1, Edge);
      Rect (X, Y, 1, DY, Edge);
      Rect (X + DX - 1, Y, 1, DY, Edge);
   end Box;
   --  A toolbar button as Files draws one: only its icon while idle, dimmed when it cannot be used; a box behind
   --  it while the pointer is over it, pressed, or while what it switches is on.
   procedure Add_Button (Op : Command; Icon : String; On : Boolean := False) is
      Slot : constant := 32;
      Hovered : constant Boolean := Under_Pointer (Cursor, Toolbar_Top + 4, Slot, 32);
   begin
      if Cursor + Slot > Width then
         return;
      end if;
      Count := Count + 1;
      Controls (Count) := (Cursor, Toolbar_Top + 4, Slot, 32, Op);
      if Hovered and then Win.Pressed then
         Box (Cursor + 2, Toolbar_Top + 6, Slot - 4, 28, Pressed_Color, Border_Color);
      elsif On then
         Box (Cursor + 2, Toolbar_Top + 6, Slot - 4, 28, Selection_Color, Border_Color);
      elsif Hovered then
         Box (Cursor + 2, Toolbar_Top + 6, Slot - 4, 28, Hover_Color, Border_Color);
      end if;
      Viewer_Icons.Draw (Shapes, Viewer_Icons.Shape (Icon), Cursor + 6, Toolbar_Top + 10, 20,
                         (if Enabled (Op) then Text_Color else Disabled_Text_Color));
      Cursor := Cursor + Slot;
   end Add_Button;
   --  The thin line between two groups of buttons.
   procedure Divider is
   begin
      if Cursor + 13 <= Width then
         Rect (Cursor + 6, Toolbar_Top + 13, 1, 13, Border_Color);
      end if;
      Cursor := Cursor + 13;
   end Divider;
   --  The zoom as a field showing the percentage, which a click edits.
   procedure Zoom_Field is
      Field : constant := 60;
   begin
      if Cursor + Field + 4 > Width then
         return;
      end if;
      Count := Count + 1;
      Controls (Count) := (Cursor, Toolbar_Top + 4, Field + 4, 32, Zoom_Percent);
      Box (Cursor + 2, Toolbar_Top + 6, Field, 28, Input_Color,
           (if Under_Pointer (Cursor, Toolbar_Top + 4, Field + 4, 32) then Hover_Color else Border_Color));
      Label (Cursor + 10, Toolbar_Top + 9, Field - 12, Integer'Image (Integer (Tab.Factor * 100.0)) & "%",
             (if Enabled (Zoom_Percent) then Text_Color else Disabled_Text_Color));
      Zoom_Label := Labels.Last_Index;
      Cursor := Cursor + Field + 4;
   end Zoom_Field;
begin
   Rect (0, Toolbar_Top, Width, 40, Toolbar_Color);
   Rect (0, Toolbar_Top + 39, Width, 1, Border_Color);
   Add_Button (Menu, "menu");
   Add_Button (Choose, "open");
   Add_Button (Save_Pages_In_Place, "save");
   Divider;
   Add_Button (Go_Back, "back");
   Add_Button (Go_Forward, "forward");
   Add_Button (Previous_Page, "previous-page");
   Add_Button (Next_Page, "next-page");
   Add_Button (Go_To, "go-to");
   Divider;
   Add_Button (Smaller, "zoom-out");
   Zoom_Field;
   Add_Button (Larger, "zoom-in");
   Add_Button (Fit_Page, "fit-page");
   Add_Button (Fit_Width, "fit-width");
   Divider;
   --  A mirrored frame turns its icons round too: the turns keep their direction by swapping first.
   Add_Button (Rotate_Left, (if RTL then "rotate-right" else "rotate-left"));
   Add_Button (Rotate_Right, (if RTL then "rotate-left" else "rotate-right"));
   Add_Button (Switch_Mode, (case Tab.Layout is
                 when Single => "single", when Spread => "spread", when Continuous => "continuous",
                 when Continuous_Spread => "continuous-spread"));
   Divider;
   Add_Button (Find_Text, "search");
   Add_Button (Show_Info, "info");
   Add_Button (Toggle_Sidebar, "sidebar", On => Sidebar);
   Add_Button (Show_Overview, "overview", On => Dialog = Page_Grid);
   Divider;
   Add_Button (Focus, "focus");
   Add_Button (Full_Screen, "full-screen");
   Add_Button (Reload, "repair", On => Info.Repair_Mode);
   Add_Button (Close_Tab, "close");
end Toolbar;
