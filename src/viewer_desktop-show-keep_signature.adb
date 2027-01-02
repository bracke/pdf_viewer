separate (Viewer_Desktop.Show)
function Keep_Signature (SVG : String) return String is
   Path : constant String := Signature_Folder & "/signature-" & Viewer_Files.Random_ID & ".svg";
begin
   if not Ada.Directories.Exists (Signature_Folder) then
      Ada.Directories.Create_Path (Signature_Folder);
   end if;
   return (if Viewer_Files.Write (Path, SVG) then Path else "");
exception
   when Ada.Directories.Name_Error | Ada.Directories.Use_Error => return "";  --  AQ: the folder cannot be made.
end Keep_Signature;
