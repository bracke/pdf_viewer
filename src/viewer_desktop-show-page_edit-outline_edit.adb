separate (Viewer_Desktop.Show.Page_Edit)
procedure Outline_Edit is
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
   Start_Outline;
   if Op = Add_Outline_Entry then
      Ask_Title (Text ("page") & T.Page'Image);
   elsif T.Row > T.Outline_Edit.Last_Index then
      return;
   elsif Op = Rename_Outline_Entry then
      Ask_Title (To_String (T.Outline_Edit (T.Row).Title));
   elsif Op = Remove_Outline_Entry then
      Viewer_Outline_Edits.Remove (T.Outline_Edit, T.Row);
      Viewer_Outline_Edits.Show (T.Outline_Edit, T.Panel.Entries);
      T.Row := Positive'Max (1, Positive'Min (T.Row, Viewer_Outline_Edits.Count (T.Panel.Entries)));
      Message := To_Unbounded_String (Text ("outline_entry_removed"));
   else
      T.Outline_Edit (T.Row).Page := T.Page;
      Viewer_Outline_Edits.Show (T.Outline_Edit, T.Panel.Entries);
      Message := To_Unbounded_String (Text ("outline_entry_pointed"));
   end if;
end Outline_Edit;
