separate (Viewer_Desktop.Show)
procedure Page_Edit (Op : Command) is
   T : View renames Tabs (Current);

   --  The current page turned a quarter more in new PDFs, the order of every page made first.
   procedure Turn_Page is
      Count : constant Natural := Inspect (App, T.Id).Pages;
   begin
      if not Arranged (T, Count) then
         T.Order.Clear;
         for P in 1 .. Count loop
            T.Order.Append (Pdflib.Page_Copies.Page_Choice'(Source => 1, Page => P, Turn => 0, others => <>));
         end loop;
      end if;
      for C of T.Order loop
         if C.Page = T.Page then
            C.Turn := Pdflib.Page_Copies.Quarter_Turns ((Natural (C.Turn) + 1) mod 4);
            Message := To_Unbounded_String (Text ("page_turned_in_copies") & Natural'Image (90 * Natural (C.Turn)));
         end if;
      end loop;
   end Turn_Page;

   --  One more blank page after the current page in new PDFs, or none.
   procedure Blank_Edit is
      Count : constant Natural := (if T.Blanks.Contains (T.Page) then T.Blanks.Element (T.Page) else 0);
   begin
      if Op = Remove_Blank_Pages then
         T.Blanks.Exclude (T.Page);
         Message := To_Unbounded_String (Text ("blanks_removed"));
      elsif Count >= Viewer_Page_Copies.Max_Blanks then
         Message := To_Unbounded_String (Text ("limit"));
      else
         T.Blanks.Include (T.Page, Count + 1);
         Message := To_Unbounded_String (Text ("blank_inserted") & Natural'Image (Count + 1));
      end if;
   end Blank_Edit;

   --  Adding, renaming, removing and pointing outline entries.
   procedure Outline_Edit is separate;
begin
   case Op is
      when Crop_Pages =>
         Cropping := not Cropping;
         Redacting := False;
         Placing := False;
         Linking := False;
         Signing := False;
         Crop_Points := 0;
         Measuring := False;
         Message := To_Unbounded_String (Text (if Cropping then "crop_hint" else "crop_off"));
      when Redact_Areas =>
         Redacting := not Redacting;
         Cropping := False;
         Placing := False;
         Linking := False;
         Signing := False;
         Crop_Points := 0;
         Measuring := False;
         Message := To_Unbounded_String (Text (if Redacting then "redact_hint" else "redact_off"));
      when Remove_Redactions =>
         T.Redactions.Clear;
         Message := To_Unbounded_String (Text ("redactions_removed"));
      when Remove_Crops =>
         T.Crops.Clear;
         Keep_Crops;
         Message := To_Unbounded_String (Text ("crops_removed"));
      when Add_Outline_Entry .. Point_Outline_Entry =>
         Outline_Edit;
      when Turn_Page_In_Copies =>
         Turn_Page;
      when Save_Pages_In_Place =>
         --  Asked for every time: the pages left out are gone from the file.
         Dialog := Confirm_Action;
      when Insert_Blank_Page .. Remove_Blank_Pages =>
         Blank_Edit;
      when Leave_Out_Page =>
         if T.Left_Out.Contains (T.Page) then
            T.Left_Out.Delete (T.Page);
            Message := To_Unbounded_String (Text ("page_kept_again"));
         else
            T.Left_Out.Insert (T.Page);
            Message := To_Unbounded_String (Text ("page_left_out"));
         end if;
      when others => null;
   end case;
   Win.Dirty := True;
end Page_Edit;
