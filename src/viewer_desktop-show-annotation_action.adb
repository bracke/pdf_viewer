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
      when Remove_Annotation | Restore_Annotation | Recolour_Annotation =>
         if Op = Recolour_Annotation then
            C.Recoloured := True;
            C.Color := Pen.Color;
         elsif Op = Restore_Annotation then
            C := (Page => C.Page, Position => C.Position, Bounds => C.Bounds, others => <>);
         else
            C.Removed := True;
            C.Retargeted := False;
            C.Retexted := False;
         end if;
         if Local.Put_Change (S.Data, C) then
            S.Due := Time_First;
            Message := To_Unbounded_String
              (Text (case Op is when Remove_Annotation => "annotation_removed",
                       when Recolour_Annotation => "annotation_recoloured", when others => "annotation_restored"));
         else
            Message := To_Unbounded_String (Text ("limit"));
         end if;
      when Retarget_Link =>
         --  The link's target as it is now, to be changed in the dialog.
         Annotating := C;
         Field := Wide.To_Unbounded_Wide_Wide_String
           (UTF.Decode
              (if C.Retargeted then
                 (if C.Target_Page > 0 then Ada.Strings.Fixed.Trim (C.Target_Page'Image, Ada.Strings.Left)
                  else To_String (C.URI))
               elsif Navigation."=" (R.Target.Kind, Navigation.External_URI) then To_String (R.Target.URI)
               elsif Navigation."=" (R.Target.Kind, Navigation.Internal_Destination)
                 and then R.Target.Destination.Page > 0
               then Ada.Strings.Fixed.Trim (R.Target.Destination.Page'Image, Ada.Strings.Left)
               else ""));
         Caret := Wide.Length (Field);
         Origin := 0;
         Message := Null_Unbounded_String;
         Dialog := Export_Path;
      when others => raise Program_Error;
   end case;
end Annotation_Action;
