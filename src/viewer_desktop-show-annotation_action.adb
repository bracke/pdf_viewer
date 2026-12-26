separate (Viewer_Desktop.Show)
procedure Annotation_Action (Op : Command) is
   T : View renames Tabs (Current);
   S : Record_State renames States (T.Slot);
   R : constant Viewer_Details.Row := T.Panel.Entries (Chosen_Annotation);
   Index : constant Natural := Local.Change_Index (S.Data, T.Panel.Page, R.Position);
   C : Local.Annotation_Change :=
     (if Index > 0 then S.Data.Changes (Index)
      else (Page => T.Panel.Page, Position => R.Position, Bounds => R.Bounds, others => <>));
begin
   Intent := Op;
   Pen.Boxing := False;
   Editing := 0;
   case Op is
      when Edit_Annotation =>
         Annotating := C;
         Field := Wide.To_Unbounded_Wide_Wide_String
           (UTF.Decode (To_String (if C.Retexted then C.Body_Text elsif Length (R.Full_Text) > 0 then R.Full_Text
                                   else R.Caption)));
         Caret := Wide.Length (Field);
         Origin := Caret;
         Dialog := Edit_Note;
      when Remove_Annotation | Restore_Annotation =>
         C.Removed := Op = Remove_Annotation;
         C.Retexted := C.Retexted and then Op = Remove_Annotation;
         if Local.Put_Change (S.Data, C) then
            S.Due := Time_First;
            Message := To_Unbounded_String
              (Text (if Op = Remove_Annotation then "annotation_removed" else "annotation_restored"));
         else
            Message := To_Unbounded_String (Text ("limit"));
         end if;
      when others => raise Program_Error;
   end case;
end Annotation_Action;
