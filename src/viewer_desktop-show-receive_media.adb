separate (Viewer_Desktop.Show)
procedure Receive_Media (Version : Stamp; Value : Viewer_Media.Lists.Vector; Partial : Boolean) is
   use type Viewer_Details.Kind;
   function Caption (Item : Viewer_Media.Summary) return String is
      function Part (Present : Boolean; Value : String) return String is (if Present then "  " & Value else "");
   begin
      return Text (if Item.Embedded then "media" else "media_external") & "  " & To_String (Item.Name)
        & Part (Length (Item.Media_Type) > 0, To_String (Item.Media_Type))
        & Part (True, Text ("page") & Natural'Image (Item.Page))
        & Part (Length (Item.Description) > 0, To_String (Item.Description));
   end Caption;

   --  The rows of Category Media, taken out of Items.
   procedure Drop_Media (Items : in out Viewer_Details.Rows.Vector) is
   begin
      for I in reverse 1 .. Items.Last_Index loop
         if Items (I).Category = Viewer_Details.Media then
            Items.Delete (I);
         end if;
      end loop;
   end Drop_Media;
begin
   for I in Tabs.all'Range loop
      if Tabs (I).Id = Version.Id and then Tabs (I).Signed_Document = Version.Document then
         declare
            T : View renames Tabs (I);
            Found : Viewer_Details.Rows.Vector;
         begin
            T.Media := Value;
            for K in 1 .. Value.Last_Index loop
               Found.Append
                 (Viewer_Details.Row'(Category => Viewer_Details.Media,
                                      Caption => To_Unbounded_String (Caption (Value (K))),
                                      Field_Name => Value (K).Name, Clip => (if Value (K).Embedded then K else 0),
                                      Bounds => Value (K).Rect, others => <>));
            end loop;
            if Partial then
               Found.Append
                 (Viewer_Details.Row'(Category => Viewer_Details.Media,
                                      Caption => To_Unbounded_String (Text ("media_partial")), others => <>));
            end if;
            Drop_Media (T.Files);
            T.Files.Append (Found);
            if T.Panel.Page > 0 then
               Drop_Media (T.Panel.Entries);
               declare
                  Attachments : Natural := 0;
               begin
                  while Attachments < T.Panel.Entries.Last_Index
                    and then T.Panel.Entries (Attachments + 1).Category = Viewer_Details.Attachment
                  loop
                     Attachments := Attachments + 1;
                  end loop;
                  T.Panel.Entries.Insert_Vector (Attachments + 1, Found);
               end;
            end if;
            if I = Current and then not Value.Is_Empty then
               Message := To_Unbounded_String (Text ("media_found"));
            end if;
            Win.Dirty := True;
         end;
      end if;
   end loop;
end Receive_Media;
