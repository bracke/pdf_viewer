separate (Viewer_Desktop.Show)
procedure Name_Stamps (Code : String) is
   type Code_List is array (Positive range <>) of String (1 .. 2);
   Codes : constant Code_List :=
     ["en", "de", "da", "fr", "es", "sv", "nb", "nl", "it", "pt", "fi", "ar", "he", "fa", "ur", "yi"];
   Texts : Viewer_Copies.Text_Sets.Set;
begin
   for C of Codes loop
      Set_Locale (C);
      Texts.Include (Text ("stamp_default"));
   end loop;
   Set_Locale (Code);
   Texts.Include (Text ("stamp_default"));
   Viewer_Copies.Name_Approved (Texts);
end Name_Stamps;
