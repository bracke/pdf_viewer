separate (Viewer_Desktop.Show.Frame.Draw)
procedure Draw_Info is
   use type Viewer_Details.Kind;
   Y : Natural := 96;
   procedure Line (S : String) is
   begin
      if Y + 26 < Top + CH then
         Label (Side + 18, Y, CW, S);
         Y := Y + 28;
      end if;
   end Line;
   procedure Repair_Details is
   begin
      if Info.Repaired then
         Line (Text ("repaired"));
         for Code in Repair_Flags'Range loop
            if Info.Repairs (Code) then
               Line (Text (case Code is
                              when Diagnostics.Xref_Reconstructed => "repair_xref",
                              when Diagnostics.Header_Offset_Applied => "repair_header",
                              when Diagnostics.Stream_Length_Repaired => "repair_stream",
                              when Diagnostics.Page_Tree_Rebuilt => "repair_tree"));
            end if;
         end loop;
      end if;
   end Repair_Details;

begin
   Line (Text ("show_info") & "   " & To_String (Tab.Name));
   Line (To_String (Tab.Panel.Version) & "    " & Text ("pages") & Info.Pages'Image & "    "
         & Info.Size'Image & " " & Text ("bytes"));
   Line (Text (if Info.Security.Encrypted then "encrypted" else "plain") & "    "
         & Text (if Allowed (App, Tab.Id, Copy_Text) then "copy_ok" else "no_copy"));
   Line (Text (if Allowed (App, Tab.Id, Accessible_Text) then "access_ok" else "no_access"));
   if Info.Inconsistent then
      Line (Text ("restricted"));
   end if;
   Repair_Details;
   if Tab.Panel.Inert_Activity then
      Line (Text ("inert"));
   end if;
   if Tab.Panel.Partial then
      Line (Text ("limited_data"));
   end if;
   for R of Tab.Panel.Entries loop
      if R.Category = Viewer_Details.Information then
         Line (To_String (R.Caption));
      end if;
   end loop;
end Draw_Info;
