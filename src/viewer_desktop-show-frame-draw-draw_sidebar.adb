separate (Viewer_Desktop.Show.Frame.Draw)
procedure Draw_Sidebar is
   Y : Natural := 114;
   --  A change as one row: what it does, its page, and the words.
   function Change_Row (C : Viewer_Compare.Change) return String is
      use type Viewer_Compare.Change_Kind;
   begin
      return Text ("change_" & Ada.Characters.Handling.To_Lower (C.Kind'Image)) & "  " & Text ("page")
        & C.Page'Image & "  "
        & (case C.Kind is
              when Viewer_Compare.Added => To_String (C.After),
              when Viewer_Compare.Removed => To_String (C.Before),
              when Viewer_Compare.Changed => To_String (C.Before) & "  ->  " & To_String (C.After));
   end Change_Row;
   procedure User_Rows is
   begin
      if Row_Count = 0 then
         Label (10, Y, Side - 14, Text (if Panel_Mode = Results and then Reader.Scanning then "searching"
                                      elsif Panel_Mode /= Changes then "empty_list"
                                      elsif Length (Tab.Compared) = 0 then "compare_none" else "compare_same"));
      end if;
      Tab.Row := Integer'Max (1, Integer'Min (Tab.Row, Row_Count));
      for I in Integer'Max (1, Tab.Row - 4) .. Row_Count loop
         exit when Y + 26 > Top + CH;
         if I = Tab.Row then
            Rect (4, Y - 2, Side - 8, 26, Selected_Item_Color);
         end if;
         if Panel_Mode = Marks then
            declare
               M : Local.Mark renames States (Tab.Slot).Data.Entries (I);
            begin
               Label (10, Y, Side - 14, Text (Ada.Characters.Handling.To_Lower (M.Kind'Image))
                      & "  " & Color_Name (M.Color)
                      & M.Page'Image & "  " & To_String (M.Body_Text) & "  " & To_String (M.Quote));
            end;
         elsif Panel_Mode = Changes then
            Label (10, Y, Side - 14, Change_Row (Tab.Changes (I)));
         else
            Label (10, Y, Side - 14, Text ("page") & Reader.Hits (I).Span.Page'Image & "  "
                   & To_String (Reader.Hits (I).Snippet));
         end if;
         Y := Y + 28;
      end loop;
   end User_Rows;

   procedure Document_Rows is
      --  The change kept for a row's annotation, or 0.
      function Changed (R : Viewer_Details.Row) return Natural is
        (if Viewer_Details."=" (R.Category, Viewer_Details.Annotation) and then R.Position > 0 and then Has_State
         then Local.Change_Index (States (Tab.Slot).Data, Tab.Panel.Page, R.Position) else 0);
   begin
      if Tab.Panel.Page /= Tab.Page then
         Label (10, Y, Side - 14, Text ("loading"));
         return;
      end if;
      if Row_Count = 0 then
         Label (10, Y, Side - 14, Text ("empty_list"));
      end if;
      for I in Integer'Max (1, Tab.Row - 4) .. Row_Count loop
         exit when Y + 26 > Top + CH;
         declare
            R : Viewer_Details.Row renames Tab.Panel.Entries (Source_Row (I));
            X : constant Natural := 10 + 12 * Natural'Min (6, R.Level - 1);
         begin
            if I = Tab.Row then
               Rect (4, Y - 2, Side - 8, 26, Selected_Item_Color);
            end if;
            Label (X, Y, Side - X - 4,
                   (if R.Withheld then Text ("withheld") & "  " & To_String (R.Caption)
                    elsif Changed (R) > 0 and then States (Tab.Slot).Data.Changes (Changed (R)).Removed then
                      Text ("annotation_removed_row") & "  " & To_String (R.Caption)
                    elsif Changed (R) > 0 then
                      Text ("annotation_retexted_row") & "  "
                      & To_String (States (Tab.Slot).Data.Changes (Changed (R)).Body_Text)
                    elsif Length (R.Caption) > 0 then To_String (R.Caption)
                    else Text (Ada.Characters.Handling.To_Lower (R.Category'Image))));
            Y := Y + 28;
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
            Thumb_Cell (Place, I, 4, Y, Side - 8, 0, Side, Edge);
            Page_Label (I, Place);
            Y := Y + Thumb_Row;
         end;
      end loop;
   end Preview_Rows;

begin
   Label (10, 82, Side - 14, Text (Section_Key) & "   F4");
   if Info.Pages = 0 then
      return;
   elsif Panel_Mode in Marks | Results | Changes then
      User_Rows;
   elsif Panel_Mode /= Thumbnails then
      Document_Rows;
   else
      Preview_Rows;
   end if;
end Draw_Sidebar;
