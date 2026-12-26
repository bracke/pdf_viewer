separate (Viewer_Desktop.Show)
procedure Page_Edit (Op : Command) is
   T : View renames Tabs (Current);

   --  The outline as edited, taken from the document's first.
   procedure Start_Outline is
   begin
      if not T.Outline_Edited then
         T.Outline_Edit := Viewer_Outline_Edits.From_Rows (T.Panel.Entries);
         T.Outline_Edited := True;
      end if;
   end Start_Outline;

   --  Opens the note dialog on Title for the outline entry's title.
   procedure Ask_Title (Title : String) is
   begin
      Intent := Op;
      Editing := 0;
      Origin := 0;
      Field := Wide.To_Unbounded_Wide_Wide_String (UTF.Decode (Title));
      Caret := Wide.Length (Field);
      Dialog := Edit_Note;
   end Ask_Title;
begin
   case Op is
      when Crop_Pages =>
         Cropping := not Cropping;
         Crop_Points := 0;
         Measuring := False;
         Message := To_Unbounded_String (Text (if Cropping then "crop_hint" else "crop_off"));
      when Remove_Crops =>
         T.Crops.Clear;
         Keep_Crops;
         Message := To_Unbounded_String (Text ("crops_removed"));
      when Leave_Out_Page =>
         if T.Left_Out.Contains (T.Page) then
            T.Left_Out.Delete (T.Page);
            Message := To_Unbounded_String (Text ("page_kept_again"));
         else
            T.Left_Out.Insert (T.Page);
            Message := To_Unbounded_String (Text ("page_left_out"));
         end if;
      when Add_Outline_Entry =>
         Start_Outline;
         Ask_Title (Text ("page") & T.Page'Image);
      when Rename_Outline_Entry =>
         Start_Outline;
         if T.Row <= T.Outline_Edit.Last_Index then
            Ask_Title (To_String (T.Outline_Edit (T.Row).Title));
         end if;
      when Remove_Outline_Entry =>
         Start_Outline;
         if T.Row <= T.Outline_Edit.Last_Index then
            Viewer_Outline_Edits.Remove (T.Outline_Edit, T.Row);
            Viewer_Outline_Edits.Show (T.Outline_Edit, T.Panel.Entries);
            T.Row := Positive'Max (1, Positive'Min (T.Row, Viewer_Outline_Edits.Count (T.Panel.Entries)));
            Message := To_Unbounded_String (Text ("outline_entry_removed"));
         end if;
      when others => null;
   end case;
   Win.Dirty := True;
end Page_Edit;
