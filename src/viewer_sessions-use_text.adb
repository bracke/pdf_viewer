separate (Viewer_Sessions)
procedure Use_Text (Item : Secret; Action : not null access procedure (Text : String)) is
begin
   Action (Item.Bytes (1 .. Item.Used));
end Use_Text;
