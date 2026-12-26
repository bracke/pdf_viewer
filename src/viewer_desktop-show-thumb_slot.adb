separate (Viewer_Desktop.Show)
function Thumb_Slot (Version : Stamp; Page : Positive) return Positive is
begin
   for T of Tabs.all loop
      if T.Id = Version.Id and then T.Id /= 0 then
         return 1 + Place_Of (T, Page, Inspect (App, T.Id).Pages) mod Thumbs'Length;
      end if;
   end loop;
   return 1 + Page mod Thumbs'Length;
end Thumb_Slot;
