with Viewer_Stamp_Text;
separate (Viewer_Desktop.Show)
function Export_File (Store : Viewer_Files.Owner; Item : Transfer) return Local.Outcome is
   Source : constant String := To_String (Item.Source);
   Target : constant String := To_String (Item.Target);
   --  The marks, or the pages as arranged, written into the source itself.
   function In_Place return Local.Outcome is
     (if Item.Kind = Write_In_Place then Viewer_Copies.Save_In_Place (Item.Data, Source, Item.Permitted, Item.Fills)
      else Viewer_Page_Copies.Save_In_Place
        (Store, Item.Data, Source, Item.Choices, Item.Crops, Item.Outline, Item.Outline_Edited));
   --  A new PDF of pages, or one per part of a split.
   function Pages_Written return Local.Outcome is
     (if not Item.Parts.Is_Empty
      then Viewer_Page_Copies.Split (Store, Item.Data, Source, Target, Item.Parts, Item.Replace, Item.Crops)
      else Viewer_Page_Copies.Save
        (Store, Item.Data, Source, To_String (Item.Other), Target, Item.Choices, Item.Replace,
         To_String (Item.List), Item.Crops, Item.Outline, Item.Outline_Edited, Item.Other_Crops));
begin
   case Item.Kind is
      when Write_JSON | Write_MD =>
         return Local.Export (Store, Item.Data, Source, Target, Item.Kind = Write_MD, Item.Replace, Item.Permitted);
      when Write_PDF =>
         return Viewer_Copies.Save (Store, Item.Data, Source, Target, Item.Replace, Item.Permitted, Item.Fills);
      when Write_PNG =>
         return Viewer_Page_Files.Save_Page
           (Store, Item.Data, Source, Target, Item.Page, Item.Replace, Item.Permitted, Item.DPI, Item.Layers);
      when Write_All_PNG =>
         return Viewer_Page_Files.Save_Pages
           (Store, Item.Data, Source, Target, Item.Replace, Item.Permitted, Item.DPI, Item.Layers);
      when Write_Text =>
         return Viewer_Page_Files.Save_Text
           (Store, Item.Data, Source, Target, Item.Replace, Item.Permitted, Item.Layers);
      when Write_Copy =>
         return Viewer_Page_Files.Save_As (Store, Item.Data, Source, Target, Item.Replace);
      when Write_In_Place | Write_Pages_In_Place =>
         --  The marks or pages are in the file then, so its old state goes; the new file has a new fingerprint, so
         --  a state left behind would never be used for it.
         return Result : constant Local.Outcome := In_Place
         do
            if Result = Local.Ready and then Local.Delete (Store, Item.Data) /= Local.Ready then
               null;
            end if;
         end return;
      when Write_Pages =>
         return Pages_Written;
      when Write_Smaller =>
         return Viewer_Compactions.Save
           (Store, Item.Data, Source, Target, Hostkit.Resources.Beside_Executable ("share/fonts/urw-base35"),
            Item.Keep_Images, Item.Replace, Item.Shrink, Item.Quality);
      when Write_Flattened =>
         return Viewer_Flattenings.Save
           (Store, Item.Data, Source, Target, Hostkit.Resources.Beside_Executable ("share/fonts/urw-base35"),
            Item.Fills, Item.Replace);
      when Write_Summary =>
         declare
            Count : Natural;
         begin
            return Viewer_Comment_Summary.Save
              (Store, Item.Data, Source, Target, Hostkit.Resources.Beside_Executable ("share/fonts/urw-base35"),
               Hostkit.Resources.Beside_Executable ("share/fonts/DejaVuSans.ttf"), Item.Names, Item.With_Pages,
               Item.Replace, Count);
         end;
      when Write_Linearized =>
         return Viewer_Linearizations.Save
           (Store, Item.Data, Source, Target, Hostkit.Resources.Beside_Executable ("share/fonts/urw-base35"),
            Item.Fills, Item.Replace);
      when Write_Signed =>
         return Viewer_Signing.Save
           (Store, Item.Data, Source, To_String (Item.Other), Target, Item.Replace, Item.Fills);
      when Write_Redacted =>
         return Viewer_Redactions.Save
           (Store, Item.Data, Source, Target, Hostkit.Resources.Beside_Executable ("share/fonts/urw-base35"),
            Item.Areas, Item.Replace);
      when Write_Protected | Write_Unprotected =>
         return Viewer_Page_Copies.Save_Protected
           (Store, Item.Data, Source, Target, Item.Replace, Remove => Item.Kind = Write_Unprotected);
      when Write_Stamped =>
         declare
            Stamp : Pdflib.Page_Copies.Stamping := Item.Stamp;
         begin
            --  A picture's bytes come from the file chosen for it; one too large to read is left empty, which
            --  the copy refuses.
            for Picture of Stamp.Pictures loop
               begin
                  Picture.Data := Viewer_Files.Read (To_String (Item.Other), Pdflib.Page_Copies.Max_Picture_Bytes);
               exception
                  when Viewer_Files.File_Error =>
                     Picture.Data := Null_Unbounded_String;
               end;
            end loop;
            return Viewer_Page_Copies.Save_Stamped
              (Store, Item.Data, Source, Target, Stamp, Item.Replace,
               Viewer_Stamp_Text.Stamp_Fonts (Hostkit.Resources.Beside_Executable ("share/fonts/DejaVuSans.ttf")));
         end;
      when Write_Comments =>
         return Viewer_Exchange.Save (Store, Item.Data, Source, Target, Item.Replace);
      when Write_Attachment =>
         return Viewer_Page_Files.Save_Attachment
           (Store, Item.Data, Source, Target, Item.Page, To_String (Item.Extension), Item.Replace,
            Item.Permitted);
      when others =>
         raise Program_Error;
   end case;
end Export_File;
