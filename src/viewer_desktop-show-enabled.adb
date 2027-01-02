with Pdflib.Annotations;
separate (Viewer_Desktop.Show)
function Enabled (Op : Command) return Boolean is
   --  A sound or video can be played when the document has one, and paused or stopped while one plays.
   function Media_Enabled (Op : Command) return Boolean is
     (if Op = Play_Media then Has_State and then Allowed (App, Tabs (Current).Id, Read_Page)
        and then (for some M of Tabs (Current).Media => M.Embedded)
      else Viewer_Players.State (Player) /= Viewer_Players.Idle);
   --  Printing needs the document's permission; comparing needs its text and a file opened without a password.
   function Output_Enabled (Op : Command) return Boolean is
     (if Op in Play_Media .. Stop_Media then Media_Enabled (Op)
      else Has_State and then
        (if Op = Print_Document then Allowed (App, Tabs (Current).Id, Print_Pages)
         else not States (Tabs (Current).Slot).Data.Encrypted and then Allowed (App, Tabs (Current).Id, Search_Page)));
   --  Revocation can be checked online for a readable document with signatures.
   function Online_Enabled return Boolean is
     (Allowed (App, Tabs (Current).Id, Read_Page) and then not Tabs (Current).Failed
      and then not Tabs (Current).Signatures.Is_Empty);
   --  Drawing tools need a page to edit, undo and redo a change in the current tab's marks, and the
   --  online revocation check a signed document.
   function Tool_Enabled (Op : Command) return Boolean is
     (case Op is
         when Pen_Color | Pen_Width => True,
         when Check_Online => Online_Enabled,
         when Undo_Mark | Redo_Mark => Can_Edit and then not Local.Mark_History.Is_Empty
           (if Op = Undo_Mark then States (Tabs (Current).Slot).Data.Undo else States (Tabs (Current).Slot).Data.Redo),
         when others => Can_Edit and then Tabs (Current).Mapping.Width > 0);
   --  Reading, searching and selecting need the document's permission.
   function Document_Enabled (Op : Command) return Boolean is
     (case Op is
         when Mark_Text => Can_Edit and then not Tabs (Current).Reader.Selection.Boxes.Is_Empty,
         when Copy_Region => Allowed (App, Tabs (Current).Id, Copy_Text),
         when Copy_Selection => Allowed (App, Tabs (Current).Id, Copy_Text)
           and then Length (Tabs (Current).Reader.Selection.Content) > 0,
         when Next_Match | Previous_Match => not Tabs (Current).Reader.Hits.Is_Empty,
         when Find_Text => Allowed (App, Tabs (Current).Id, Search_Page),
         when Reflow_View => Tabs (Current).Reflowing or else Allowed (App, Tabs (Current).Id, Copy_Text),
         when Go_Back => Tabs (Current).Past.Count > 0,
         when Go_Forward => Tabs (Current).Future.Count > 0,
         when Reload => Allowed (App, Tabs (Current).Id, Reopen),
         when Print_Document | Compare_Documents | Play_Media .. Stop_Media => Output_Enabled (Op),
         when others => Allowed (App, Tabs (Current).Id, Read_Page));
   --  Whether a command that writes a file or the trusted certificates can run.
   function Saving_Enabled (Op : Command) return Boolean is
     (case Op is
         when Export_JSON | Export_MD | Export_PDF | Export_Page | Export_All_Pages | Export_Text =>
            Export_Enabled (Op),
         when Save_Copy => Has_State,
         when Save_Attachment => Chosen_File > 0 and then Export_Enabled (Save_Copy),
         when Arrange_Pages | Merge_PDF | Split_PDF => Change_Enabled (Viewer_Copies.Assemble),
         when Save_Redacted => Change_Enabled (Viewer_Copies.Modify) and then not Tabs (Current).Redactions.Is_Empty,
         when Save_Smaller | Save_Smaller_Lossless => Change_Enabled (Viewer_Copies.Nothing),
         when Save_Flattened => Change_Enabled (Viewer_Copies.Modify),
         when Save_Linearized => Change_Enabled (Viewer_Copies.Nothing),
         when Save_Summary | Save_Summary_Pages => Change_Enabled (Viewer_Copies.Nothing),
         --  The copy is in the clear, so a protected document needs the owner's rights, as removing protection does.
         when Save_Archival =>
           Has_State
             and then Change_Enabled (if States (Tabs (Current).Slot).Data.Encrypted then Viewer_Copies.Protection
                                      else Viewer_Copies.Nothing),
         when Check_Archival | Check_Accessibility => Has_State and then Allowed (App, Tabs (Current).Id, Read_Page),
         when Save_Accessible | Save_Properties | Attach_File | Set_Page_Labels =>
           Change_Enabled (Viewer_Copies.Modify),
         when Add_Link | Add_Text_Field | Add_Check_Box | Add_Radio_Button | Add_Drop_Down | Add_Signature_Field =>
           Change_Enabled (Viewer_Copies.Modify),
         when Remove_Attachment => Change_Enabled (Viewer_Copies.Modify) and then Chosen_Removable,
         when Search_Folder | Batch_Copies | Pictures_To_PDF => True,
         when Sign_Copy => Change_Enabled (Viewer_Copies.Fill_Forms),
         when Protect_Copy => Change_Enabled (Viewer_Copies.Protection),
         when Unprotect_Copy => Change_Enabled (Viewer_Copies.Protection)
           and then States (Tabs (Current).Slot).Data.Encrypted,
         when Stamp_Footer .. Stamp_Picture => Change_Enabled (Viewer_Copies.Modify),
         --  A signature is a mark, drawn like the others; its picture can be chosen without a document.
         when Sign_With_Picture => Tool_Enabled (Draw_Ink),
         when Choose_Signature => True,
         when Draw_Signature | Type_Signature => Tool_Enabled (Draw_Ink),
         when Export_Comments => Has_State,
         when Import_Comments => Can_Edit,
         when Save_In_Place => Export_Enabled (Export_PDF) and then Can_Edit,
         when Trust_Certificate => Can_Write,
         when Trusted_List => Persistent,
         when Forget_Trust => Can_Write and then not Anchors.Is_Empty,
         when others => False);
   --  Changing an annotation of the document needs one chosen that its flags let change.
   function Annotation_Enabled (Op : Command) return Boolean is
      T : View renames Tabs (Current);
      Index : constant Natural := (if Can_Edit then Chosen_Annotation else 0);
   begin
      if Index = 0 then
         return False;
      end if;
      declare
         R : constant Viewer_Details.Row := T.Panel.Entries (Index);
         Change : constant Natural := Local.Change_Index (States (T.Slot).Data, T.Panel.Page, R.Position);
         Removed : constant Boolean := Change > 0 and then States (T.Slot).Data.Changes (Change).Removed;
      begin
         return (case Op is
                    when Edit_Annotation => not R.Locked_Text and then not Removed,
                    when Remove_Annotation => not R.Locked and then not Removed,
                    when Recolour_Annotation => R.Recolourable and then not R.Locked and then not Removed,
                    when Retarget_Link =>
                      Viewer_Details."=" (R.Category, Viewer_Details.Link) and then not R.Locked and then not Removed,
                    when others => Change > 0);
      end;
   end Annotation_Enabled;
   --  A reply answers the note chosen among the local marks, or the comment chosen in Details or Annotations
   --  that copies keep.
   function Reply_Enabled return Boolean is
      T : View renames Tabs (Current);
   begin
      if not Can_Edit then
         return False;
      elsif Panel_Mode = Marks then
         return T.Row in 1 .. States (T.Slot).Data.Entries.Last_Index
           and then Local."=" (States (T.Slot).Data.Entries (T.Row).Kind, Local.Note);
      elsif Chosen_Annotation = 0 then
         return False;
      end if;
      declare
         R : constant Viewer_Details.Row := T.Panel.Entries (Chosen_Annotation);
         Change : constant Natural := Local.Change_Index (States (T.Slot).Data, T.Panel.Page, R.Position);
      begin
         return Viewer_Details."=" (R.Category, Viewer_Details.Annotation)
           and then not (Change > 0 and then States (T.Slot).Data.Changes (Change).Removed);
      end;
   end Reply_Enabled;
   --  A note among the local marks, not one carrying a status, which readers do not show.
   function Icon_Enabled return Boolean is
     (Can_Edit and then Panel_Mode = Marks
      and then Tabs (Current).Row in 1 .. States (Tabs (Current).Slot).Data.Entries.Last_Index
      and then Local."=" (States (Tabs (Current).Slot).Data.Entries (Tabs (Current).Row).Kind, Local.Note)
      and then Pdflib.Annotations."=" (States (Tabs (Current).Slot).Data.Entries (Tabs (Current).Row).State,
                                      Pdflib.Annotations.No_State));
   --  A window opens while fewer than Max_Windows are; a tab moves out of a window with more than one;
   --  the other tab commands need a tab.
   function Window_Enabled (Op : Command) return Boolean is
     (case Op is
         when New_Window => Open_Count < Max_Windows,
         when Move_To_Window => Open_Count < Max_Windows and then Tabs (Current).Id /= 0
           and then (for some I in Tabs.all'Range => I /= Current and then Tabs (I).Id /= 0),
         when Close_Window => True,
         when Move_Tab_Left => Tabs (Current).Id /= 0
           and then (for some I in Tabs.all'First .. Current - 1 => Tabs (I).Id /= 0),
         when Move_Tab_Right => Tabs (Current).Id /= 0
           and then (for some I in Current + 1 .. Tabs.all'Last => Tabs (I).Id /= 0),
         when others => Tabs (Current).Id /= 0);
   --  Cropping needs a page, and outline edits the current page's details, with an entry chosen in the outline.
   function Page_Edit_Enabled (Op : Command) return Boolean is separate;
begin
   return (case Op is
      when Edit_Annotation .. Recolour_Annotation => Annotation_Enabled (Op),
      when Choose | Menu | Quit | Full_Screen | Toggle_Sidebar | Focus | Change_Theme | Change_Language | Shortcuts
         | Show_Settings | Reset_Settings
         | Toggle_Reload | Toggle_Dark | Toggle_System_Trust | Toggle_Auto_Revocation => True,
      when Close_Tab | Next_Tab | Previous_Tab | New_Window .. Move_Tab_Right => Window_Enabled (Op),
      when Recent_Files => not Settings.Recent.Is_Empty,
      when Switch_Pane => Split,
      when Clear_Recent => Can_Write and then Settings.Writable and then not Settings.Recent.Is_Empty,
      when Bookmark_Page | Add_Note | Reset_Marks | Forget_State => Can_Edit,
      when Reply_Comment | Set_Review_Status => Reply_Enabled,
      when Set_Note_Icon => Icon_Enabled,
      when Filter_Comments | Sort_Comments =>
         Tabs (Current).Id /= 0 and then Allowed (App, Tabs (Current).Id, Read_Page),
      when Draw_Ink .. Redo_Mark | Check_Online => Tool_Enabled (Op),
      when Browse_Marks => Has_State,
      when Export_JSON .. Forget_Trust | Save_In_Place | Split_PDF .. Import_Comments => Saving_Enabled (Op),
      when Save_Pages_In_Place .. Remove_Redactions => Page_Edit_Enabled (Op),
      when others => Document_Enabled (Op));
end Enabled;
