with Viewer_Signature_Art;

separate (Viewer_Desktop.Show)
procedure Finish_Sketch is
   T : View renames Tabs (Current);
   S : Record_State renames States (T.Slot);
   --  The ink marks drawn since sketching started, on the page of the first of them.
   Inks : Local.Marks.Vector;
   function Before (M : Local.Mark) return Boolean is (for some B of Sketch_Before => B.Id = M.Id);
begin
   for M of S.Data.Entries loop
      if Local."=" (M.Kind, Local.Ink) and then not Before (M) and then (Inks.Is_Empty or else M.Page = Inks (1).Page)
      then
         Inks.Append (M);
      end if;
   end loop;
   declare
      Art : constant Viewer_Signature_Art.Drawing := Viewer_Signature_Art.Drawn (Inks);
      Path : constant String := (if Length (Art.SVG) = 0 then "" else Keep_Signature (To_String (Art.SVG)));
      M : Local.Mark;
      Corners : Local.Point_Lists.Vector;
   begin
      if Length (Art.SVG) = 0 then
         Message := To_Unbounded_String (Text ("signature_draw_empty"));
         return;
      elsif Path'Length = 0 or else Path'Length > Viewer_Settings.Longest_Signature then
         Message := To_Unbounded_String (Text ("signature_not_kept"));
         return;
      end if;
      --  The strokes give way to the signature mark, in the box they filled.
      for Ink of Inks loop
         for I in 1 .. S.Data.Entries.Last_Index loop
            if S.Data.Entries (I).Id = Ink.Id then
               Local.Remove (S.Data, I);
               exit;
            end if;
         end loop;
      end loop;
      Corners.Append (Art.Box.Lower_Left);
      Corners.Append (Art.Box.Upper_Right);
      M.Kind := Local.Picture;
      M.Page := Inks (1).Page;
      M.Anchor := Art.Box.Lower_Left;
      M.Strokes.Append (Corners);
      M.Body_Text := To_Unbounded_String (Path);
      M.Opacity := Settings.Signature_Opacity;
      M.Color := Pen.Color;
      M.Width := 1;
      if not S.Data.Encrypted then
         M.Label := To_Unbounded_String (Text ("signature_description"));
      end if;
      Settings.Signature_Picture := To_Unbounded_String (Path);
      Settings_Dirty := Can_Write and then Settings.Writable;
      Sketching := False;
      S.Due := Time_First;
      if Local.Put (S.Data, M) then
         Pen := (Active => True, Adjusting => True, Tool => Local.Ink, Color => Pen.Color, Width => Pen.Width,
                 Stamp_Text => Pen.Stamp_Text, others => <>);
         Win.Pen := True;
         Message := To_Unbounded_String (Text ("signature_drawn"));
      else
         Message := To_Unbounded_String (Text ("limit"));
      end if;
   end;
end Finish_Sketch;
