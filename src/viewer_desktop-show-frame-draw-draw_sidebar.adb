with Pdflib.Annotations;
with Guikit.Layout;
with Guikit.Menu_Tree;
separate (Viewer_Desktop.Show.Frame.Draw)
--  The sidebar as Files draws its folder tree, with guikit's menu tree: a bordered panel with a shadow, a title band
--  naming the section and holding the close button, rows in Files' shades for chosen, pressed and hovered, and
--  guikit's scrollbar while the rows or thumbnails go on past the panel.
procedure Draw_Sidebar is
   Line : constant := 22;
   Row_Height : constant := 28;
   Y : Natural := Side_Rows;
   --  How many rows or thumbnails there are, how many fit, and the first shown.
   Total : constant Natural := (if Panel_Mode = Thumbnails then Info.Pages else Row_Count);
   Capacity : constant Natural :=
     (if Panel_Mode = Thumbnails then Thumb_Rows else Natural'Max (1, (Top + CH - Side_Rows) / Row_Height));
   Scrolls : constant Boolean := Total > Capacity;
   Bar_W : constant Natural := (if Scrolls then Guikit.Layout.Scrollbar_Width (Line) else 0);
   --  The rows inside the panel's border, short of the scrollbar.
   Row_W : constant Natural := Natural'Max (1, Side - 2 - Bar_W);
   Rows : Guikit.Menu_Tree.Menu_Tree_Row_Vectors.Vector;
   --  A row whose text starts Depth steps in, as Files indents its tree's folders. The menu tree shades the row;
   --  its text is a label of its own, whole, so that a screen reader has all of it where the row cuts it off.
   procedure Row (S : String; Depth : Natural; Chosen : Boolean) is
      Hovered : constant Boolean := Under_Pointer (1, Y, Row_W, Row_Height);
      Text_X : constant Natural := 12 * Natural'Min (6, Depth) + Line;
   begin
      Rows.Append (Guikit.Menu_Tree.Menu_Tree_Row'
        (X => 1, Y => Y, Width => Row_W, Height => Row_Height, Triangle_X => Text_X - Line, Selected => Chosen,
         Hovered => Hovered, Pressed => Hovered and then Win.Pressed, others => <>));
      Label (Text_X, Y + (Row_Height - Line) / 2, Natural'Max (1, Row_W - Text_X - 6), S);
   end Row;
   --  A change as one row: what it does, its page, and the words.
   function Change_Row (C : Viewer_Compare.Change) return String is
      use type Viewer_Compare.Change_Kind;
   begin
      return Text ("change_" & Ada.Characters.Handling.To_Lower (C.Kind'Image)) & "  " & Text ("page")
        & C.Page'Image & "  "
        & (case C.Kind is
              when Viewer_Compare.Added => To_String (C.After),
              when Viewer_Compare.Removed => To_String (C.Before),
              when Viewer_Compare.Changed => To_String (C.Before) & "  ->  " & To_String (C.After),
              when Viewer_Compare.Drawn => "");
   end Change_Row;
   procedure User_Rows is
   begin
      if Row_Count = 0 then
         Label (10, Y + 3, Side - 14, Text (if Panel_Mode = Results and then Reader.Scanning then "searching"
                                          elsif Panel_Mode /= Changes then "empty_list"
                                          elsif Length (Tab.Compared) = 0 then "compare_none" else "compare_same"));
      end if;
      Tab.Row := Integer'Max (1, Integer'Min (Tab.Row, Row_Count));
      for I in Integer'Max (1, Tab.Row - 4) .. Row_Count loop
         exit when Y + Row_Height > Top + CH;
         if Panel_Mode = Marks then
            declare
               M : Local.Mark renames States (Tab.Slot).Data.Entries (I);
               --  A reply is indented under what it answers, and named a reply, or a status when it carries one.
               Reply : constant Boolean := M.Reply_To /= [1 .. 32 => ' '] or else M.Reply_To_Annotation > 0;
            begin
               Row ((if Pdflib.Annotations."/=" (M.State, Pdflib.Annotations.No_State) then Text ("review_status")
                     elsif Reply then Text ("reply") else Text (Ada.Characters.Handling.To_Lower (M.Kind'Image)))
                    & (if Local."=" (M.Kind, Local.Note)
                         and then Pdflib.Annotations."=" (M.State, Pdflib.Annotations.No_State)
                       then "  " & Text ("icon_" & Ada.Characters.Handling.To_Lower (M.Icon'Image)) else "")
                    & "  " & Color_Name (M.Color)
                    & M.Page'Image & "  " & To_String (M.Body_Text) & "  " & To_String (M.Quote),
                    (if Reply then 1 else 0), I = Tab.Row);
            end;
         elsif Panel_Mode = Changes then
            Row (Change_Row (Tab.Changes (I)), 0, I = Tab.Row);
         else
            Row (Text ("page") & Reader.Hits (I).Span.Page'Image & "  " & To_String (Reader.Hits (I).Snippet), 0,
                 I = Tab.Row);
         end if;
         Y := Y + Row_Height;
      end loop;
   end User_Rows;

   procedure Document_Rows is
      Names : constant Viewer_Comment_Summary.Words := Summary_Words;
      --  A comment's kind, or its status, and its author, before its text.
      function Annotation_Row (R : Viewer_Details.Row) return String is
        ((if Pdflib.Annotations."/=" (R.Review, Pdflib.Annotations.No_State) then To_String (Names.States (R.Review))
          else To_String (Names.Kinds (R.Note_Kind)))
         & (if Length (R.Author) > 0 then "  " & To_String (R.Author) else "") & "  " & To_String (R.Caption));
      --  The change to the widget on the shown page of the form field of row R, or 0.
      function Field_Change (R : Viewer_Details.Row) return Natural is
      begin
         for W of Tab.Panel.Entries loop
            if Viewer_Details."=" (W.Category, Viewer_Details.Widget) and then W.Position > 0
              and then W.Field_Name = R.Field_Name
            then
               return Local.Change_Index (States (Tab.Slot).Data, Tab.Panel.Page, W.Position);
            end if;
         end loop;
         return 0;
      end Field_Change;
      --  The change kept for a row's annotation, or for a form field's widget on the shown page, or 0.
      function Changed (R : Viewer_Details.Row) return Natural is
        (if R.Category in Viewer_Details.Annotation | Viewer_Details.Link
           and then R.Position > 0 and then Has_State
         then Local.Change_Index (States (Tab.Slot).Data, Tab.Panel.Page, R.Position)
         elsif Viewer_Details."=" (R.Category, Viewer_Details.Field) and then Has_State then Field_Change (R)
         else 0);
   begin
      if Tab.Panel.Page /= Tab.Page then
         Label (10, Y + 3, Side - 14, Text ("loading"));
         return;
      end if;
      if Row_Count = 0 then
         Label (10, Y + 3, Side - 14, Text ("empty_list"));
      end if;
      for I in Integer'Max (1, Tab.Row - 4) .. Row_Count loop
         exit when Y + Row_Height > Top + CH;
         declare
            R : Viewer_Details.Row renames Tab.Panel.Entries (Source_Row (I));
         begin
            Row ((if R.Withheld then Text ("withheld") & "  " & To_String (R.Caption)
                  elsif Changed (R) > 0 and then States (Tab.Slot).Data.Changes (Changed (R)).Removed then
                    Text ("annotation_removed_row") & "  " & To_String (R.Caption)
                  elsif Changed (R) > 0 and then States (Tab.Slot).Data.Changes (Changed (R)).Retargeted then
                    Text ("link_retargeted_row") & "  "
                    & (if States (Tab.Slot).Data.Changes (Changed (R)).Target_Page > 0
                       then Text ("page") & States (Tab.Slot).Data.Changes (Changed (R)).Target_Page'Image
                       else To_String (States (Tab.Slot).Data.Changes (Changed (R)).URI))
                  elsif Changed (R) > 0 then
                    Text ("annotation_retexted_row") & "  "
                    & To_String (States (Tab.Slot).Data.Changes (Changed (R)).Body_Text)
                  elsif Viewer_Details."=" (R.Category, Viewer_Details.Annotation) then Annotation_Row (R)
                  elsif Length (R.Caption) > 0 then To_String (R.Caption)
                  else Text (Ada.Characters.Handling.To_Lower (R.Category'Image))), R.Level - 1, I = Tab.Row);
            Y := Y + Row_Height;
         end;
      end loop;
   end Document_Rows;

   --  How far the page at thumbnail position Place turns in new PDFs, in degrees.
   function Turn_Of (Place : Positive) return Natural is
     (if Arranged (Tab, Info.Pages) and then Place <= Tab.Order.Last_Index
      then 90 * Natural (Tab.Order (Place).Turn) else 0);

   --  Page I's number under its thumbnail at position Place, and whether new PDFs leave it out, turn it or put
   --  blank pages after it.
   procedure Page_Label (I, Place : Positive) is
   begin
      if Tab.Left_Out.Contains (I) or else Turn_Of (Place) /= 0 or else Tab.Blanks.Contains (I) then
         Label (8, Y + Thumb_Edge, Side - 12,
                I'Image & (if Tab.Left_Out.Contains (I) then " " & Text ("left_out") else "")
                & (if Turn_Of (Place) /= 0 then " " & Text ("turned") & Turn_Of (Place)'Image else "")
                & (if Tab.Blanks.Contains (I) then " +" & Ada.Strings.Fixed.Trim (Tab.Blanks.Element (I)'Image,
                   Ada.Strings.Left) & " " & Text ("blank") else ""));
      else
         Label (Side / 2 - 12, Y + Thumb_Edge, Side / 2, I'Image);
      end if;
   end Page_Label;

   --  The column keeps where it was scrolled to, until the page changes to one it does not show; it then starts
   --  two thumbnails above that page, as it always did.
   procedure Follow_Page is
      Place : constant Positive := Place_Of (Tab, Tab.Page, Info.Pages);
   begin
      if Tab.Thumb_Start = 0
        or else (Tab.Thumb_Seen /= Tab.Page and then Place not in Tab.Thumb_Start .. Tab.Thumb_Start + Thumb_Rows - 1)
      then
         Tab.Thumb_Start := Integer'Max (1, Place - 2);
      end if;
      Tab.Thumb_Seen := Tab.Page;
      Tab.Thumb_Start := Integer'Max (1, Integer'Min (Tab.Thumb_Start, Info.Pages));
   end Follow_Page;

   procedure Preview_Rows is
      Edge : constant Positive := Thumb_Edge;
   begin
      --  The thumbnails start a line below the rows, where presses on them are found.
      Y := Side_Rows + 1;
      Follow_Page;
      for Place in Tab.Thumb_Start .. Info.Pages loop
         exit when Place - Tab.Thumb_Start >= Thumb_Rows;
         declare
            I : constant Positive := Shown (Tab, Place, Info.Pages);
         begin
            if I = Tab.Page then
               Rect (4, Y, Side - 8, Edge + 22, Selected_Item_Color);
            end if;
            --  While the arrows move through the thumbnails, the current one has a ring, as a focused field does.
            if I = Tab.Page and then Tab.Thumb_Keys then
               Rect (4, Y, Side - 8, 2, Selection_Color);
               Rect (4, Y + Edge + 20, Side - 8, 2, Selection_Color);
               Rect (4, Y, 2, Edge + 22, Selection_Color);
               Rect (Side - 6, Y, 2, Edge + 22, Selection_Color);
            end if;
            Thumb_Cell (Place, I, 4, Y, Natural'Max (1, Side - 8 - Bar_W), 0, Side, Edge);
            Page_Label (I, Place);
            Y := Y + Thumb_Row;
         end;
      end loop;
   end Preview_Rows;

   Config : constant Guikit.Menu_Tree.Menu_Tree_Configuration :=
     (Line_Height => Line, Title_Height => Side_Title, others => <>);
   No_Buttons : Guikit.Menu_Tree.Menu_Tree_Button_Vectors.Vector;
   --  The panel's border, shadow and title band, as Files draws its tree panel's.
   procedure Chrome is
   begin
      Guikit.Menu_Tree.Draw_Frame
        (Rectangles => Background, Text => Labels, Clip_Width => Width, Clip_Height => Height, Region_X => 0,
         Region_Y => Top, Region_Width => Side, Region_Height => CH, Title => To_Unbounded_String (Text (Section_Key)),
         Config => Config, Rows => Rows, Buttons => No_Buttons);
   end Chrome;
   --  guikit's close button in the title band, which hides the sidebar, and guikit's scrollbar beside the rows.
   procedure Close_And_Scrollbar is
      Close : constant Guikit.Layout.Close_Button_Layout := Side_Close (Side);
      First : constant Natural :=
        (if Panel_Mode = Thumbnails then Integer'Max (1, Tab.Thumb_Start) - 1 else Integer'Max (1, Tab.Row - 4) - 1);
      Track : constant Natural := Natural'Max (0, Top + CH - Side_Rows - 1);
   begin
      if Close.Visible then
         Guikit.Widgets.Draw_Close_Button
           (Background, Labels, Width, Height, Close.X, Close.Y, Close.Width, Close.Height, Line,
            Under_Pointer (Close.X, Close.Y, Close.Width, Close.Height),
            Win.Pressed and then Under_Pointer (Close.X, Close.Y, Close.Width, Close.Height));
         Count := Count + 1;
         Controls (Count) := (Close.X, Close.Y, Close.Width, Close.Height, Toggle_Sidebar);
      end if;
      if Scrolls then
         Guikit.Widgets.Draw_Scrollbar
           (Rectangles => Background, Clip_Width => Width, Clip_Height => Height, Track_X => Side - 1 - Bar_W,
            Track_Y => Side_Rows, Track_Length => Track,
            Thumb => Guikit.Layout.Calculate_Scrollbar_Thumb
              (Track_Length => Track, Visible_Amount => Capacity, Total_Amount => Total,
               Scroll_Position => Natural'Min (First, Total - Capacity), Max_Scroll => Total - Capacity,
               Min_Length => Guikit.Layout.Scrollbar_Min_Thumb (Line)),
            Line_Height => Line, Room => Bar_W);
      end if;
   end Close_And_Scrollbar;
begin
   if Info.Pages = 0 then
      Chrome;
      return;
   elsif Panel_Mode in Marks | Results | Changes then
      User_Rows;
   elsif Panel_Mode /= Thumbnails then
      Document_Rows;
   end if;
   Chrome;
   if Panel_Mode = Thumbnails then
      Preview_Rows;
   end if;
   Close_And_Scrollbar;
end Draw_Sidebar;
