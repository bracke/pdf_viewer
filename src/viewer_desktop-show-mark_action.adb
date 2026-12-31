separate (Viewer_Desktop.Show)
procedure Mark_Action (Op : Command) is
   T : View renames Tabs (Current);
   M : Local.Mark;
   --  Bookmark the page, or highlight the selected text.
   procedure Add_Mark is
      S : Record_State renames States (T.Slot);
   begin
      M.Page := T.Page;
      M.Anchor := Position_Of (T).Anchor;
      if Op = Mark_Text then
         M.Kind := Local.Highlight;
         M.Boxes := T.Reader.Selection.Boxes;
         M.Anchor := M.Boxes.First_Element.Box (1);
         M.Page := M.Boxes.First_Element.Page;
         if Allowed (App, T.Id, Save_Quote) and then Length (T.Reader.Selection.Content) <= 512 then
            M.Quote := T.Reader.Selection.Content;
         end if;
      end if;
      if T.Panel.Page = M.Page and then not S.Data.Encrypted then
         M.Label := T.Panel.Label;
      end if;
      if Local.Put (S.Data, M) then
         S.Due := Time_First;
         Message := To_Unbounded_String (Text ("mark_added"));
      else
         Message := To_Unbounded_String (Text ("limit"));
      end if;
   end Add_Mark;
   --  Save into the PDF at once once the user has agreed for this document, else ask first.
   procedure Save_Or_Ask is
   begin
      if Agreed_Sources.Contains (To_String (T.Source)) then
         Save_Into_Source;
      else
         Dialog := Confirm_Action;
      end if;
   end Save_Or_Ask;
   --  Ask for the page list, proposing the order the thumbnails were dragged into or every page, or for the
   --  other document of a merge.
   procedure Pick_Pages is
      Count : constant Natural := Inspect (App, T.Id).Pages;
   begin
      Pending_Other := Null_Unbounded_String;
      Pending_List := Null_Unbounded_String;
      if Op = Arrange_Pages and then Count > 0 then
         Field := Wide.To_Unbounded_Wide_Wide_String
           (UTF.Decode (if Natural (T.Order.Length) = Count or else not T.Left_Out.Is_Empty
                           or else not T.Blanks.Is_Empty
                        then Viewer_Page_Copies.Image (Viewer_Page_Copies.Kept (T.Order, Count, T.Left_Out, T.Blanks))
                        else Viewer_Page_Copies.All_Pages (Count)));
         Caret := Wide.Length (Field);
      elsif Op = Split_PDF and then Count > 0 then
         Field := Wide.To_Unbounded_Wide_Wide_String (UTF.Decode (Viewer_Page_Copies.Halves (Count)));
         Caret := Wide.Length (Field);
      end if;
      Dialog := Pick_Input;
   end Pick_Pages;
begin
   Intent := Op;
   Pen.Boxing := False;
   Mark_Index := 1;
   Finding := False;
   Editing := 0;
   Origin := 0;
   Caret := 0;
   Field := Wide.Null_Unbounded_Wide_Wide_String;
   case Op is
      when Bookmark_Page | Mark_Text => Add_Mark;
      when Add_Note => Dialog := Edit_Note;
      when Browse_Marks => Dialog := Mark_List;
      when Recent_Files => Dialog := Recent_List;
      when Clear_Recent | Reset_Marks | Forget_State | Forget_Trust => Dialog := Confirm_Action;
      when Export_JSON | Export_MD | Export_PDF | Export_Page | Export_All_Pages | Export_Text | Save_Copy
         | Trust_Certificate =>
         Dialog := Export_Path;
      when Save_Attachment => Save_File (Chosen_File, Chosen_Name);
      when Arrange_Pages | Merge_PDF | Split_PDF => Pick_Pages;
      when Save_In_Place => Save_Or_Ask;
      when Save_Pages_In_Place .. Remove_Redactions => Page_Edit (Op);
      when Save_Redacted .. Save_Linearized => Dialog := Export_Path;
      when Sign_Copy =>
         --  The key file first, then the new PDF; a password held from before is not the key file's.
         Pending_Other := Null_Unbounded_String;
         Viewer_Copies.Save_Key.Drop;
         Viewer_Copies.Document_Key.Drop;
         Dialog := Export_Path;
      when Protect_Copy | Unprotect_Copy =>
         --  The new PDF first, then, for a protected one, its passwords.
         Pending_Other := Null_Unbounded_String;
         Viewer_Copies.New_Key.Drop;
         Viewer_Copies.New_Owner_Key.Drop;
         Dialog := Export_Path;
      when Stamp_Picture =>
         --  Two clicks give the picture's box on a page (Crop_Click), then the picture file and the new PDF.
         Placing := not Placing;
         Cropping := False;
         Redacting := False;
         Crop_Points := 0;
         Measuring := False;
         Message := To_Unbounded_String (Text (if Placing then "stamp_picture_place" else "stamp_picture_off"));
      when Stamp_Footer .. Stamp_Bates =>
         --  The text first, then the new PDF.
         Pending_Other := Null_Unbounded_String;
         Field := Wide.To_Unbounded_Wide_Wide_String
           (UTF.Decode (case Op is
                           when Stamp_Footer => Text ("stamp_footer_default"),
                           when Stamp_Header => Ada.Directories.Base_Name (To_String (Tabs (Current).Source)),
                           when Stamp_Watermark => Text ("stamp_watermark_default"),
                           when others => "000001"));
         Caret := Wide.Length (Field);
         Dialog := Export_Path;
      when Export_Comments | Import_Comments => Dialog := Export_Path;
      when Trusted_List => Dialog := Trust_List;
      when Edit_Annotation .. Recolour_Annotation => Annotation_Action (Op);
      when others => raise Program_Error;
   end case;
end Mark_Action;
