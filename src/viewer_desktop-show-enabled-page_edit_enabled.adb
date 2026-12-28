separate (Viewer_Desktop.Show.Enabled)
function Page_Edit_Enabled (Op : Command) return Boolean is
begin
   return (case Op is
      when Crop_Pages | Leave_Out_Page | Turn_Page_In_Copies | Redact_Areas =>
        Inspect (App, Tabs (Current).Id).Pages > 0,
      when Remove_Crops => not Tabs (Current).Crops.Is_Empty,
      when Remove_Redactions => not Tabs (Current).Redactions.Is_Empty,
      when Add_Outline_Entry => Inspect (App, Tabs (Current).Id).Pages > 0
        and then Tabs (Current).Panel.Page = Tabs (Current).Page,
      when others => Sidebar and then Panel_Mode = Contents and then Tabs (Current).Panel.Page = Tabs (Current).Page
        and then Tabs (Current).Row <= Viewer_Outline_Edits.Count (Tabs (Current).Panel.Entries));
end Page_Edit_Enabled;
