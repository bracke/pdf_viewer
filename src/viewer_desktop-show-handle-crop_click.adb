separate (Viewer_Desktop.Show.Handle)
function Crop_Click return Boolean is
   Page : Pages.Page_Descriptor;
   Found : Boolean := False;

   --  Sets Box as the crop box of Number, replacing one it had.
   procedure Set (Number : Positive; Box : Geometry.Rectangle) is
   begin
      for I in reverse 1 .. Tab.Crops.Last_Index loop
         if Tab.Crops (I).Page = Number then
            Tab.Crops.Delete (I);
         end if;
      end loop;
      Tab.Crops.Append (Pdflib.Page_Copies.Page_Choice'(Source => 1, Page => Number, Turn => 0, Cropped => True,
                                                         Crop => Box, others => <>));
   end Set;
   --  The crop box with corners A and B in default user space, for this page or, with Shift, every page.
   procedure Finish (A, B : Geometry.Point) is
      Box : constant Geometry.Rectangle :=
        ((Long_Float'Min (A.X, B.X), Long_Float'Min (A.Y, B.Y)),
         (Long_Float'Max (A.X, B.X), Long_Float'Max (A.Y, B.Y)));
   begin
      Crop_Points := 0;
      if Geometry.Width (Box) < 1.0 or else Geometry.Height (Box) < 1.0 then
         Message := To_Unbounded_String (Text ("crop_too_small"));
      elsif E.Shift then
         for Number in 1 .. Info.Pages loop
            Set (Number, Box);
         end loop;
         Message := To_Unbounded_String (Text ("pages_cropped"));
         Keep_Crops;
      else
         Set (Tab.Page, Box);
         Message := To_Unbounded_String (Text ("page_cropped"));
         Keep_Crops;
      end if;
   end Finish;

   --  The current page's descriptor, Found False until it is known.
   procedure Find_Page is
   begin
      for D of Known loop
         if D.Id = Tab.Id and then D.Document = Info.Version.Document and then D.Page.Index = Tab.Page then
            Page := D.Page;
            Found := True;
         end if;
      end loop;
   end Find_Page;
   --  The area with canonical corners A and B marked for redaction on this page.
   procedure Mark_Area (A, B : Geometry.Point) is
      Box : constant Geometry.Rectangle :=
        ((Long_Float'Min (A.X, B.X), Long_Float'Min (A.Y, B.Y)),
         (Long_Float'Max (A.X, B.X), Long_Float'Max (A.Y, B.Y)));
   begin
      Crop_Points := 0;
      if Geometry.Width (Box) < 1.0 or else Geometry.Height (Box) < 1.0 then
         Message := To_Unbounded_String (Text ("redact_too_small"));
      elsif Natural (Tab.Redactions.Length) >= Pdflib.Page_Copies.Redactions.Max_Areas then
         Message := To_Unbounded_String (Text ("limit"));
      else
         Tab.Redactions.Append (Pdflib.Page_Copies.Redactions.Area'(Page => Tab.Page, Box => Box));
         Message := To_Unbounded_String (Text ("area_marked"));
      end if;
   end Mark_Area;
   --  The box with canonical corners A and B on this page for a picture, then the dialog for its file.
   procedure Place (A, B : Geometry.Point) is
      Box : constant Geometry.Rectangle :=
        ((Long_Float'Min (A.X, B.X), Long_Float'Min (A.Y, B.Y)),
         (Long_Float'Max (A.X, B.X), Long_Float'Max (A.Y, B.Y)));
   begin
      Crop_Points := 0;
      if Geometry.Width (Box) < 1.0 or else Geometry.Height (Box) < 1.0 then
         Message := To_Unbounded_String (Text ("picture_too_small"));
      else
         Placing := False;
         Place_Page := Tab.Page;
         Place_Every := E.Shift;
         Place_Box := Box;
         Place_Opacity := 100;
         Intent := Stamp_Picture;
         Pending_Other := Null_Unbounded_String;
         Field := Wide.Null_Unbounded_Wide_Wide_String;
         Caret := 0;
         Origin := 0;
         Dialog := Export_Path;
      end if;
   end Place;
   --  The link's or new field's area with corners A and B in default user space on this page, then the dialog for
   --  its target or name.
   procedure Link_Area (A, B : Geometry.Point) is
      Box : constant Geometry.Rectangle :=
        ((Long_Float'Min (A.X, B.X), Long_Float'Min (A.Y, B.Y)),
         (Long_Float'Max (A.X, B.X), Long_Float'Max (A.Y, B.Y)));
   begin
      Crop_Points := 0;
      if Area_For /= For_Link and then (Geometry.Width (Box) < 4.0 or else Geometry.Height (Box) < 4.0) then
         Message := To_Unbounded_String (Text ("field_too_small"));
      elsif Geometry.Width (Box) < 1.0 or else Geometry.Height (Box) < 1.0 then
         Message := To_Unbounded_String (Text ("link_too_small"));
      elsif Area_For /= For_Link then
         Linking := False;
         Start_Field (Tab.Page, Box);
      else
         Linking := False;
         Start_Link (Tab.Page, Box);
      end if;
   end Link_Area;
begin
   if not (Cropping or else Redacting or else Placing or else Linking or else Signing) or else Tab.Mapping.Width = 0
     or else Info.Pages = 0 or else not On_Canvas
   then
      return False;
   end if;
   Find_Page;
   declare
      P : constant Geometry.Point := Inverse (Tab.Mapping, (Long_Float (Page_X), Long_Float (Y)));
   begin
      if not Found then
         Message := To_Unbounded_String (Text ("loading"));
      elsif Signing then
         Sign_At (P);
      elsif Crop_Points = 1 and then Crop_Page = Tab.Page and then Redacting then
         Mark_Area (Crop_From, P);
      elsif Crop_Points = 1 and then Crop_Page = Tab.Page and then Linking then
         Link_Area (Geometry.Apply (Page.From_Canonical, Crop_From), Geometry.Apply (Page.From_Canonical, P));
      elsif Crop_Points = 1 and then Crop_Page = Tab.Page and then Placing then
         Place (Crop_From, P);
      elsif Crop_Points = 1 and then Crop_Page = Tab.Page then
         Finish (Geometry.Apply (Page.From_Canonical, Crop_From), Geometry.Apply (Page.From_Canonical, P));
      else
         Crop_From := P;
         Crop_Page := Tab.Page;
         Crop_Points := 1;
         Message := To_Unbounded_String (Text ("crop_next"));
      end if;
   end;
   return True;
end Crop_Click;
