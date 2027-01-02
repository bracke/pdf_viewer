separate (Viewer_Desktop.Show)
procedure Start_Signing is
begin
   Signing := True;
   Cropping := False;
   Redacting := False;
   Placing := False;
   Linking := False;
   Crop_Points := 0;
   Measuring := False;
   Pen.Active := False;
   Win.Pen := False;
   Message := To_Unbounded_String (Text ("signature_place_hint"));
end Start_Signing;
