separate (Viewer_Desktop.Show)
procedure Start_Field (Page : Positive; Area : Geometry.Rectangle) is
   package C renames Pdflib.Annotation_Copies;
   Kind : constant C.New_Field_Kind :=
     (case Area_For is when For_Check_Box => C.Check_Box, when For_Radio_Button => C.Radio_Button,
         when For_Drop_Down => C.Drop_Down, when For_Signature_Field => C.Signature_Field,
         when others => C.Text_Field);
begin
   Intent := Area_Command (Area_For);
   if Adding_Button and then not Accessible_Fixes.Fields.Is_Empty then
      --  Another button of the group: its choice next, then the copy or the next button.
      Accessible_Fixes.Fields.Append
        (C.New_Field'(Kind => Kind, Name => Accessible_Fixes.Fields.First_Element.Name, Page => Page, Area => Area,
                      others => <>));
      Accessible_Step := 1;
   else
      Accessible_Fixes := C.No_Fixes;
      Accessible_Fixes.Fields.Append (C.New_Field'(Kind => Kind, Page => Page, Area => Area, others => <>));
      Accessible_Step := 0;
   end if;
   Adding_Button := False;
   Pending_Other := Null_Unbounded_String;
   Field := Wide.Null_Unbounded_Wide_Wide_String;
   Caret := 0;
   Origin := 0;
   Message := Null_Unbounded_String;
   Dialog := Export_Path;
end Start_Field;
