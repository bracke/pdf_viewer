separate (Viewer_Desktop.Show)
function Crops_Of (Path : String) return Pdflib.Page_Copies.Choice_Vectors.Vector is
   Wanted : constant String := (if Path = "" then "" else Ada.Directories.Full_Name (Path));
begin
   if Wanted /= "" then
      for S of Shells loop
         if S.Pages /= null then
            for T of S.Pages.all loop
               if T.Id /= 0 and then Ada.Directories.Full_Name (To_String (T.Source)) = Wanted then
                  --  A tab not yet shown has not taken its crops from its state.
                  return (if T.Crops.Is_Empty and then T.Slot > 0 and then States (T.Slot).Loaded
                          then Viewer_Page_Copies.Pages_Of (States (T.Slot).Data.Crops) else T.Crops);
               end if;
            end loop;
         end if;
      end loop;
   end if;
   return Pdflib.Page_Copies.Choice_Vectors.Empty_Vector;
exception
   when Ada.Directories.Name_Error | Ada.Directories.Use_Error =>  --  AQ: audited exception boundary. A path
      return Pdflib.Page_Copies.Choice_Vectors.Empty_Vector;         --  that names no file has no crops.
end Crops_Of;
