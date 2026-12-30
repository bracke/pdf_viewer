separate (Viewer_Desktop.Show.Enabled)
function Page_Edit_Enabled (Op : Command) return Boolean is
   --  Whether the current tab's pages were arranged: dragged, turned, left out, cropped or given a new outline.
   function Pages_Changed return Boolean is
     (not Tabs (Current).Order.Is_Empty or else not Tabs (Current).Left_Out.Is_Empty
      or else not Tabs (Current).Blanks.Is_Empty
      or else not Tabs (Current).Crops.Is_Empty or else Tabs (Current).Outline_Edited);
begin
   return (case Op is
      when Save_Pages_In_Place => Change_Enabled (Viewer_Copies.Assemble) and then Pages_Changed
        and then not States (Tabs (Current).Slot).Data.Encrypted,
      when Crop_Pages | Leave_Out_Page | Turn_Page_In_Copies | Redact_Areas | Insert_Blank_Page =>
        Inspect (App, Tabs (Current).Id).Pages > 0,
      when Remove_Blank_Pages => Tabs (Current).Blanks.Contains (Tabs (Current).Page),
      when Remove_Crops => not Tabs (Current).Crops.Is_Empty,
      when Remove_Redactions => not Tabs (Current).Redactions.Is_Empty,
      when Add_Outline_Entry => Inspect (App, Tabs (Current).Id).Pages > 0
        and then Tabs (Current).Panel.Page = Tabs (Current).Page,
      when others => Sidebar and then Panel_Mode = Contents and then Tabs (Current).Panel.Page = Tabs (Current).Page
        and then Tabs (Current).Row <= Viewer_Outline_Edits.Count (Tabs (Current).Panel.Entries));
end Page_Edit_Enabled;
