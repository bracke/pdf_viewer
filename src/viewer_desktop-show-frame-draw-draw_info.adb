with Ada.Containers.Vectors;
with Ada.Strings.Fixed;
with Guikit.Layout;
with Guikit.Widgets;
with Viewer_Drawings;
separate (Viewer_Desktop.Show.Frame.Draw)
--  The information pane as Files draws its own at the window's end, beside the document: the pane's colour with a
--  line along its inner edge and a band along its top, the document's name as a heading, then each field's label in
--  bold over its values, a line between fields, guikit's close button, and guikit's scrollbar while the fields go on
--  past the pane.
procedure Draw_Info is
   use type Viewer_Details.Kind;
   Line : constant := 22;
   X0 : constant Natural := Width - Pane_Room;
   Close : constant Guikit.Layout.Close_Button_Layout := Info_Close (X0, Pane_Room, Top);
   --  A line of the pane: the heading, a field's label, one of its values, or the gap after a field.
   type Style is (Heading, Name, Value, Gap);
   type Row is record
      S : Unbounded_String;
      Kind : Style := Gap;
   end record;
   package Row_Vectors is new Ada.Containers.Vectors (Positive, Row);
   Rows : Row_Vectors.Vector;
   --  How many lines fit, and the scrollbar's room once they do not.
   Visible : constant Positive := Integer'Max (1, (CH - 2 * Info_Pad) / Line);
   Bar_W : Natural := 0;
   Text_W : Natural := 0;
   function Trimmed (S : String) return String is (Ada.Strings.Fixed.Trim (S, Ada.Strings.Both));
   --  A value, wrapped at about eleven pixels a character as the labels are drawn.
   procedure Add_Value (S : String) is
   begin
      for Part of Viewer_Drawings.Wrap (S, Integer'Max (1, (Pane_Room - 2 * Info_Pad - 12) / 11)) loop
         Rows.Append (Row'(To_Unbounded_String (Part), Value));
      end loop;
   end Add_Value;
   --  A field's label, a line below the field before it.
   procedure Field (Key : String) is
   begin
      Rows.Append (Row'(Null_Unbounded_String, Gap));
      Rows.Append (Row'(To_Unbounded_String (Text (Key)), Name));
   end Field;
   procedure Size_And_Pages is
      Kilobytes : constant Long_Long_Integer := (Long_Long_Integer (Info.Size) + 1023) / 1024;
   begin
      Field ("info_size");
      Add_Value (Trimmed (Kilobytes'Image) & " kB (" & Trimmed (Info.Size'Image) & " " & Text ("bytes") & ")");
      Field ("pages");
      Add_Value (Trimmed (Info.Pages'Image));
   end Size_And_Pages;
   procedure Permissions is
   begin
      Field ("info_permissions");
      Add_Value (Text (if Info.Security.Encrypted then "encrypted" else "plain"));
      Add_Value (Text (if Allowed (App, Tab.Id, Copy_Text) then "copy_ok" else "no_copy"));
      Add_Value (Text (if Allowed (App, Tab.Id, Accessible_Text) then "access_ok" else "no_access"));
      if Info.Inconsistent then
         Add_Value (Text ("restricted"));
      end if;
   end Permissions;
   --  The PDF version, what was repaired, what is held back, and the document's own properties.
   procedure Details is
   begin
      Field ("info_details");
      if Length (Tab.Panel.Version) > 0 then
         Add_Value (To_String (Tab.Panel.Version));
      end if;
      if Info.Repaired then
         Add_Value (Text ("repaired"));
         for Code in Repair_Flags'Range loop
            if Info.Repairs (Code) then
               Add_Value (Text (case Code is
                                   when Diagnostics.Xref_Reconstructed => "repair_xref",
                                   when Diagnostics.Header_Offset_Applied => "repair_header",
                                   when Diagnostics.Stream_Length_Repaired => "repair_stream",
                                   when Diagnostics.Page_Tree_Rebuilt => "repair_tree"));
            end if;
         end loop;
      end if;
      if Tab.Panel.Inert_Activity then
         Add_Value (Text ("inert"));
      end if;
      if Tab.Panel.Partial then
         Add_Value (Text ("limited_data"));
      end if;
      for R of Tab.Panel.Entries loop
         if R.Category = Viewer_Details.Information then
            Add_Value (To_String (R.Caption));
         end if;
      end loop;
   end Details;
   --  A line of text, twice a pixel apart for the heading and the labels, as Files makes them bold.
   procedure Put (Item : Row; Y : Natural) is
      Room : constant Natural :=
        (if Item.Kind = Heading and then Close.Visible then Natural'Max (1, Close.X - X0 - Info_Pad - 4) else Text_W);
   begin
      case Item.Kind is
         when Heading | Name =>
            Label (X0 + Info_Pad, Y, Room, To_String (Item.S));
            Label (X0 + Info_Pad + 1, Y, Natural'Max (1, Room - 1), To_String (Item.S));
         when Value =>
            Label (X0 + Info_Pad, Y, Room, To_String (Item.S));
         when Gap =>
            null;
      end case;
   end Put;
   procedure Close_And_Scrollbar is
   begin
      if Close.Visible then
         Guikit.Widgets.Draw_Close_Button
           (Background, Labels, Width, Height, Close.X, Close.Y, Close.Width, Close.Height, Line,
            Under_Pointer (Close.X, Close.Y, Close.Width, Close.Height),
            Win.Pressed and then Under_Pointer (Close.X, Close.Y, Close.Width, Close.Height));
         Count := Count + 1;
         Controls (Count) := (Close.X, Close.Y, Close.Width, Close.Height, Show_Info);
      end if;
      if Bar_W > 0 then
         Guikit.Widgets.Draw_Scrollbar
           (Rectangles => Background, Clip_Width => Width, Clip_Height => Height, Track_X => Width - Bar_W,
            Track_Y => Top + 2, Track_Length => CH - 2,
            Thumb => Guikit.Layout.Calculate_Scrollbar_Thumb
              (Track_Length => CH - 2, Visible_Amount => Visible, Total_Amount => Rows.Last_Index,
               Scroll_Position => Info_Scroll, Max_Scroll => Rows.Last_Index - Visible,
               Min_Length => Guikit.Layout.Scrollbar_Min_Thumb (Line)),
            Line_Height => Line, Room => Bar_W);
      end if;
   end Close_And_Scrollbar;
begin
   Rows.Append (Row'(Tab.Name, Heading));
   Size_And_Pages;
   Permissions;
   Details;
   Bar_W := (if Rows.Last_Index > Visible then Guikit.Layout.Scrollbar_Width (Line) else 0);
   Text_W := Natural'Max (1, Pane_Room - 2 * Info_Pad - Bar_W);
   Info_Scroll := Natural'Min (Info_Scroll, Natural'Max (0, Rows.Last_Index - Visible));
   Rect (X0, Top, Pane_Room, CH, Pane_Color);
   Rect (X0, Top, 1, CH, Border_Color);
   Rect (X0, Top, Pane_Room, 2, Border_Color);
   for I in Info_Scroll + 1 .. Natural'Min (Rows.Last_Index, Info_Scroll + Visible) loop
      Put (Rows (I), Top + Info_Pad + (I - Info_Scroll - 1) * Line);
   end loop;
   Close_And_Scrollbar;
end Draw_Info;
