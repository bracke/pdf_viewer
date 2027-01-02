with Pdflib.Annotations;
separate (Viewer_Desktop.Show)
function Summary_Words return Viewer_Comment_Summary.Words is
   package PA renames Pdflib.Annotations;
   function U (Key : String) return Unbounded_String is (To_Unbounded_String (Text (Key)));
   Result : Viewer_Comment_Summary.Words;
begin
   Result.Title := U ("summary_title");
   Result.Page := U ("page");
   Result.Empty := U ("summary_empty");
   for K in PA.Annotation_Kind loop
      Result.Kinds (K) := U (case K is
                                when PA.Text => "note",
                                when PA.Free_Text => "text_box",
                                when PA.Line => "line",
                                when PA.Square => "rectangle",
                                when PA.Circle => "ellipse",
                                when PA.Polygon | PA.Poly_Line => "polygon",
                                when PA.Highlight | PA.Underline | PA.Squiggly | PA.Strike_Out => "highlight",
                                when PA.Stamp => "stamp",
                                when PA.Ink => "ink",
                                when PA.File_Attachment => "attachment",
                                when others => "annotation");
   end loop;
   for K in Local.Mark_Kind loop
      Result.Marks (K) := U (Ada.Characters.Handling.To_Lower (K'Image));
   end loop;
   for S in PA.Review_State loop
      Result.States (S) := U (case S is
                                 when PA.Accepted => "status_accepted",
                                 when PA.Rejected => "status_rejected",
                                 when PA.Cancelled => "status_cancelled",
                                 when PA.Completed => "status_completed",
                                 when PA.Marked => "status_marked",
                                 when PA.Unmarked => "status_unmarked",
                                 when others => "status_none");
   end loop;
   return Result;
end Summary_Words;
