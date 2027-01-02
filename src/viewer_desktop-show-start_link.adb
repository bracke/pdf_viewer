separate (Viewer_Desktop.Show)
procedure Start_Link (Page : Positive; Area : Geometry.Rectangle) is
begin
   Intent := Add_Link;
   Accessible_Fixes := Pdflib.Annotation_Copies.No_Fixes;
   Accessible_Fixes.Links.Append
     (Pdflib.Annotation_Copies.Link'(Page => Page, Area => Area, Target_Page => 1, others => <>));
   Accessible_Step := 0;
   Pending_Other := Null_Unbounded_String;
   Field := Wide.Null_Unbounded_Wide_Wide_String;
   Caret := 0;
   Origin := 0;
   Message := Null_Unbounded_String;
   Dialog := Export_Path;
end Start_Link;
