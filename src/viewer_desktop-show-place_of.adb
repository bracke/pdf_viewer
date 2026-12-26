separate (Viewer_Desktop.Show)
function Place_Of (Tab : View; Page : Positive; Count : Natural) return Positive is
begin
   if Arranged (Tab, Count) then
      for I in 1 .. Tab.Order.Last_Index loop
         if Tab.Order (I).Page = Page then
            return I;
         end if;
      end loop;
   end if;
   return Page;
end Place_Of;
