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
   --  Propose the selected attachment's safe file name in the path dialog.
   procedure Name_Attachment is
      Name : constant String := Viewer_Attachments.File_Name (Chosen_Name);
   begin
      Mark_Index := Chosen_File;
      Saved_Extension := To_Unbounded_String (Ada.Directories.Extension (Name));
      Field := Wide.To_Unbounded_Wide_Wide_String (UTF.Decode (Name));
      Caret := Wide.Length (Field);
      Dialog := Export_Path;
   end Name_Attachment;
begin
   Intent := Op;
   Mark_Index := 1;
   Editing := 0;
   Origin := 0;
   Caret := 0;
   Field := Wide.Null_Unbounded_Wide_Wide_String;
   case Op is
      when Bookmark_Page | Mark_Text => Add_Mark;
      when Add_Note => Dialog := Edit_Note;
      when Browse_Marks => Dialog := Mark_List;
      when Recent_Files => Dialog := Recent_List;
      when Clear_Recent | Reset_Marks | Forget_State => Dialog := Confirm_Action;
      when Export_JSON | Export_MD | Export_PDF | Export_Page | Save_Copy | Trust_Certificate => Dialog := Export_Path;
      when Save_Attachment => Name_Attachment;
      when Forget_Trust => Dialog := Confirm_Action;
      when others => raise Program_Error;
   end case;
end Mark_Action;
