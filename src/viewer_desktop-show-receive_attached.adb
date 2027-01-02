separate (Viewer_Desktop.Show)
procedure Receive_Attached (Version : Stamp; Value : Viewer_Attachments.Lists.Vector; Partial : Boolean) is
   function File_Caption (F : Viewer_Attachments.Summary) return String is
      function Part (Present : Boolean; Value : String) return String is (if Present then "  " & Value else "");
      function Count (N : Pdflib.Byte_Count) return String is
        (Ada.Strings.Fixed.Trim (N'Image, Ada.Strings.Left));
      function Size return String is
        (if F.Size >= 1_048_576 then Count (F.Size / 1_048_576) & " MiB"
         elsif F.Size >= 1024 then Count (F.Size / 1024) & " KiB" else Count (F.Size) & " B");
   begin
      return Text (if F.Embedded then "attachment" else "attachment_external") & "  " & To_String (F.Name)
        & Part (F.Size_Known, Size) & Part (F.Page > 0, Text ("page") & Natural'Image (F.Page))
        & Part (Length (F.Description) > 0, To_String (F.Description));
   end File_Caption;
begin
   for I in Tabs.all'Range loop
      if Tabs (I).Id = Version.Id and then Tabs (I).Signed_Document = Version.Document then
         declare
            T : View renames Tabs (I);
         begin
            T.Files.Clear;
            for F of Value loop
               T.Files.Append
                 (Viewer_Details.Row'(Category => Viewer_Details.Attachment,
                                      Caption => To_Unbounded_String (File_Caption (F)),
                                      Field_Name => F.Name, File => (if F.Embedded then F.Index else Natural'(0)),
                                      File_Page => (if F.Placed then F.Page else 0), Bounds => F.Rect,
                                      Full_Text => F.Exact, Removable => F.Listed,
                                      others => <>));
            end loop;
            if Partial then
               T.Files.Append
                 (Viewer_Details.Row'(Category => Viewer_Details.Attachment,
                                      Caption => To_Unbounded_String (Text ("attachments_partial")),
                                      others => <>));
            end if;
            if T.Panel.Page > 0 then
               T.Panel.Entries.Prepend_Vector (T.Files);
            end if;
            if I = Current and then not Value.Is_Empty then
               Message := To_Unbounded_String (Text ("attachments_found"));
            end if;
            Win.Dirty := True;
         end;
      end if;
   end loop;
end Receive_Attached;
