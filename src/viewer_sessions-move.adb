separate (Viewer_Sessions)
procedure Move (From : in out Secret; Into : in out Secret) is
begin
   Clear (Into);
   Into.Bytes (1 .. From.Used) := From.Bytes (1 .. From.Used);
   Into.Used := From.Used;
   Into.Characters := From.Characters;
   Clear (From);
end Move;
