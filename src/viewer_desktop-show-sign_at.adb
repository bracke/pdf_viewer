separate (Viewer_Desktop.Show)
procedure Sign_At (At_Point : Geometry.Point) is
   use type Viewer_Signature_Picture.State;
   T : View renames Tabs (Current);
   S : Record_State renames States (T.Slot);
   Pixels : Guikit.Shared_Bytes.Bytes;
   Wide_Pixels, High_Pixels : Natural := 0;
   M : Local.Mark;
   Corners : Local.Point_Lists.Vector;
begin
   if Signature_Decoded = Settings.Signature_Picture
     and then Viewer_Signature_Picture.Poll = Viewer_Signature_Picture.Ready
   then
      Viewer_Signature_Picture.Take (Pixels, Wide_Pixels, High_Pixels);
   end if;
   if Signature_Decoded = Settings.Signature_Picture
     and then Viewer_Signature_Picture.Poll = Viewer_Signature_Picture.Failed
   then
      Signing := False;
      Message := To_Unbounded_String (Text ("picture_unreadable"));
      return;
   elsif Wide_Pixels = 0 or else High_Pixels = 0 then
      Message := To_Unbounded_String (Text ("loading"));
      return;
   end if;
   declare
      Fit : constant Long_Float := Long_Float'Min (Signature_Width / Long_Float (Wide_Pixels),
                                                   Signature_Height / Long_Float (High_Pixels));
      Half_Width : constant Long_Float := Fit * Long_Float (Wide_Pixels) / 2.0;
      Half_Height : constant Long_Float := Fit * Long_Float (High_Pixels) / 2.0;
   begin
      Corners.Append (Geometry.Point'(At_Point.X - Half_Width, At_Point.Y - Half_Height));
      Corners.Append (Geometry.Point'(At_Point.X + Half_Width, At_Point.Y + Half_Height));
   end;
   M.Kind := Local.Picture;
   M.Page := T.Page;
   M.Anchor := At_Point;
   M.Strokes.Append (Corners);
   M.Body_Text := Settings.Signature_Picture;
   M.Opacity := Settings.Signature_Opacity;
   M.Color := Pen.Color;
   M.Width := 1;
   --  Copies describe the picture by this; a protected document's marks keep no label, and the file's name is used.
   if not S.Data.Encrypted then
      M.Label := To_Unbounded_String (Text ("signature_description"));
   end if;
   if Local.Put (S.Data, M) then
      S.Due := Time_First;
      Signing := False;
      --  Dragging the signature moves it and a corner resizes it, as with the other drawings.
      Pen := (Active => True, Adjusting => True, Tool => Local.Ink, Color => Pen.Color, Width => Pen.Width,
              Stamp_Text => Pen.Stamp_Text, others => <>);
      Win.Pen := True;
      Message := To_Unbounded_String (Text ("signature_placed"));
   else
      Message := To_Unbounded_String (Text ("limit"));
   end if;
end Sign_At;
