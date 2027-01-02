with Pdflib.Annotations;
separate (Viewer_Desktop.Show)
function Mark_Words (Item : Local.Mark) return String is
   package PA renames Pdflib.Annotations;
   function Key (Image : String) return String is (Ada.Characters.Handling.To_Lower (Image));
   Kind : constant String := Text (Key (Item.Kind'Image));
begin
   if PA."/=" (Item.State, PA.No_State) then
      return Kind & " " & Text ("review_status") & " "
        & Text (case Item.State is
                   when PA.Accepted => "status_accepted", when PA.Rejected => "status_rejected",
                   when PA.Cancelled => "status_cancelled", when PA.Completed => "status_completed",
                   when PA.Marked => "status_marked", when PA.Unmarked => "status_unmarked",
                   when others => "status_none");
   elsif Local."=" (Item.Kind, Local.Note) then
      return Kind & " " & Text ("icon_" & Key (Item.Icon'Image));
   end if;
   return Kind;
end Mark_Words;
