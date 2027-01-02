separate (Viewer_State)
function Encode (Value : Snapshot) return String is
   D : Document;
   Root : constant Node := D.New_Object;
   List : constant Node := D.New_Array;
   procedure Number (Obj : Node; Key : String; N : Natural) is
   begin
      D.Set_Member (Obj, Key, D.New_Integer (Long_Long_Integer (N)));
   end Number;
   procedure Text (Obj : Node; Key, S : String) is
   begin
      D.Set_Member (Obj, Key, D.New_String (S));
   end Text;
   procedure Anchor (Obj : Node; P : Geo.Point) is
   begin
      D.Set_Member (Obj, "x", D.New_Float (P.X));
      D.Set_Member (Obj, "y", D.New_Float (P.Y));
   end Anchor;
   --  The crop runs, when there are any.
   procedure Put_Crops is separate;
   --  Entered form field values.
   procedure Put_Fields is
   begin
      if not Value.Fields.Is_Empty then
         declare
            Fields : constant Node := D.New_Array;
         begin
            for F of Value.Fields loop
               declare
                  Obj : constant Node := D.New_Object;
               begin
                  Text (Obj, "name", To_String (F.Name));
                  Text (Obj, "value", To_String (F.Value));
                  D.Append (Fields, Obj);
               end;
            end loop;
            D.Set_Member (Root, "fields", Fields);
         end;
      end if;
   end Put_Fields;
   --  Changes to the document's own annotations.
   procedure Put_Changes is
   begin
      if not Value.Changes.Is_Empty then
         declare
            Changes : constant Node := D.New_Array;
         begin
            for C of Value.Changes loop
               declare
                  Obj : constant Node := D.New_Object;
               begin
                  Number (Obj, "page", C.Page);
                  Number (Obj, "position", C.Position);
                  D.Set_Member (Obj, "removed", D.New_Boolean (C.Removed));
                  D.Set_Member (Obj, "retexted", D.New_Boolean (C.Retexted));
                  Text (Obj, "text", To_String (C.Body_Text));
                  D.Set_Member (Obj, "left", D.New_Float (C.Bounds.Lower_Left.X));
                  D.Set_Member (Obj, "bottom", D.New_Float (C.Bounds.Lower_Left.Y));
                  D.Set_Member (Obj, "right", D.New_Float (C.Bounds.Upper_Right.X));
                  D.Set_Member (Obj, "top", D.New_Float (C.Bounds.Upper_Right.Y));
                  if C.Moved then
                     D.Set_Member (Obj, "frame_left", D.New_Float (C.Frame.Lower_Left.X));
                     D.Set_Member (Obj, "frame_bottom", D.New_Float (C.Frame.Lower_Left.Y));
                     D.Set_Member (Obj, "frame_right", D.New_Float (C.Frame.Upper_Right.X));
                     D.Set_Member (Obj, "frame_top", D.New_Float (C.Frame.Upper_Right.Y));
                  end if;
                  if C.Retargeted then
                     Number (Obj, "target_page", C.Target_Page);
                     Text (Obj, "uri", To_String (C.URI));
                  end if;
                  if C.Recoloured then
                     Number (Obj, "color", C.Color);
                  end if;
                  D.Append (Changes, Obj);
               end;
            end loop;
            D.Set_Member (Root, "annotations", Changes);
         end;
      end if;
   end Put_Changes;
begin
   Number (Root, "schema", 1);
   Number (Root, "revision", Value.Revision);
   Number (Root, "pages", Value.Pages);
   Text (Root, "fingerprint", Value.Digest);
   Text (Root, "basis", Basis);
   D.Set_Member (Root, "repair", D.New_Boolean (Value.Repair));
   D.Set_Member (Root, "rebuilt", D.New_Boolean (Value.Rebuilt));
   D.Set_Member (Root, "encrypted", D.New_Boolean (Value.Encrypted));
   Number (Root, "page", Value.Place.Page);
   Anchor (Root, Value.Place.Anchor);
   Number (Root, "rotation", Value.Place.Turn);
   Number (Root, "mode", Value.Place.Mode);
   Number (Root, "fit", Value.Place.Fit);
   D.Set_Member (Root, "zoom", D.New_Float (Value.Place.Factor));
   for M of Value.Entries loop
      declare
         Obj : constant Node := D.New_Object;
         Boxes : constant Node := D.New_Array;
      begin
         Text (Obj, "id", M.Id);
         Text (Obj, "created", M.Created);
         Text (Obj, "modified", M.Modified);
         Text (Obj, "kind", M.Kind'Image);
         Number (Obj, "page", M.Page);
         Number (Obj, "color", M.Color);
         Anchor (Obj, M.Anchor);
         Text (Obj, "note", To_String (M.Body_Text));
         if M.Reply_To /= [1 .. 32 => ' '] then
            Text (Obj, "reply_to", M.Reply_To);
         end if;
         if M.Reply_To_Annotation > 0 then
            Number (Obj, "reply_to_annotation", M.Reply_To_Annotation);
         end if;
         if Pdflib.Annotations."/=" (M.State, Pdflib.Annotations.No_State) then
            Text (Obj, "state", Pdflib.Annotations.State_Text (M.State));
         end if;
         if Pdflib.Annotations."/=" (M.Icon, Pdflib.Annotations.Comment) then
            Text (Obj, "icon", Pdflib.Annotations.Icon_Name (M.Icon));
         end if;
         if not Value.Encrypted then
            Text (Obj, "label", To_String (M.Label));
            Text (Obj, "quote", To_String (M.Quote));
         end if;
         for B of M.Boxes loop
            declare
               Q : constant Node := D.New_Array;
            begin
               D.Append (Q, D.New_Integer (Long_Long_Integer (B.Page)));
               for P of B.Box loop
                  D.Append (Q, D.New_Float (P.X));
                  D.Append (Q, D.New_Float (P.Y));
               end loop;
               D.Append (Boxes, Q);
            end;
         end loop;
         D.Set_Member (Obj, "quads", Boxes);
         if not M.Strokes.Is_Empty then
            declare
               Strokes : constant Node := D.New_Array;
            begin
               for S of M.Strokes loop
                  declare
                     Line : constant Node := D.New_Array;
                  begin
                     for P of S loop
                        D.Append (Line, D.New_Float (P.X));
                        D.Append (Line, D.New_Float (P.Y));
                     end loop;
                     D.Append (Strokes, Line);
                  end;
               end loop;
               D.Set_Member (Obj, "strokes", Strokes);
               Number (Obj, "width", M.Width);
               if M.Kind = Picture then
                  Number (Obj, "opacity", M.Opacity);
               end if;
            end;
         end if;
         D.Append (List, Obj);
      end;
   end loop;
   D.Set_Member (Root, "marks", List);
   --  An encrypted document's field values and annotation changes are its content: held in memory only.
   if not Value.Encrypted then
      Put_Fields;
      Put_Changes;
   end if;
   Put_Crops;
   return Jsonlib.Serializers.To_String (D, Root);
end Encode;
