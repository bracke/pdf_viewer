separate (Viewer_Desktop.Show)
procedure Receive_Thumbnail (Version : Stamp; Page, Width, Height : Positive; Data : Byte_Array) is
   Slot : constant Positive := Thumb_Slot (Version, Page);
   --  The edge the slot asked for this page at, so it is not asked for again.
   Asked : constant Natural :=
     (if Thumbs (Slot).Version.Id = Version.Id and then Thumbs (Slot).Version.Document = Version.Document
        and then Thumbs (Slot).Page = Page then Thumbs (Slot).Want else 0);
   Bytes : Byte_Vectors.Vector;
   Pixels : Byte_Array := Data;
begin
   if Width <= Largest_Thumb and then Height <= Largest_Thumb and then Data'Length = Width * Height * 4 then
      if Settings.Dark_Pages then
         Viewer_Images.Darken (Pixels);
      end if;
      for B of Pixels loop
         Bytes.Append (B);
      end loop;
      Thumbs (Slot) := (Version, Page, Width, Height,
                        Edge => (if Asked > 0 then Asked else Natural'Max (Width, Height)), Want => 0,
                        Bytes => Guikit.Shared_Bytes.To_Shared (Bytes));
      Win.Dirty := True;
   end if;
end Receive_Thumbnail;
