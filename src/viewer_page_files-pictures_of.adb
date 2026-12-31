with Ada.Strings.Unbounded;
with Pdflib.Display_Commands;
with Pdflib.Geometry;

separate (Viewer_Page_Files)
function Pictures_Of (List : Pdflib.Display_Lists.Display_List) return Viewer_Document_Files.Picture_Vectors.Vector
is
   package DC renames Pdflib.Display_Commands;
   package G renames Pdflib.Geometry;
   use type DC.Command_Kind;

   Smallest_Picture : constant := 16.0;
   Most_Pictures : constant := 64;

   type Area is record
      Left, Top, Right, Bottom : Long_Float := 0.0;
   end record;

   type Point_Array is array (1 .. 4) of G.Point;
   Corners : constant Point_Array := [(0.0, 0.0), (1.0, 0.0), (0.0, 1.0), (1.0, 1.0)];

   --  Where a drawn image's unit square lands under a page transform.
   function Area_Of (Item : DC.Command; Device : G.Matrix) return Area is
      Result : Area := (Long_Float'Last, Long_Float'Last, Long_Float'First, Long_Float'First);
   begin
      for Corner of Corners loop
         declare
            Q : constant G.Point := G.Apply (Device, Pdflib.Display_Lists.To_Canonical (Item, Corner));
         begin
            Result := (Long_Float'Min (Result.Left, Q.X), Long_Float'Min (Result.Top, Q.Y),
                       Long_Float'Max (Result.Right, Q.X), Long_Float'Max (Result.Bottom, Q.Y));
         end;
      end loop;
      return Result;
   end Area_Of;

   Points : constant G.Matrix := Pdflib.Rendering.Page_Transform (List, 72.0);
   Result : Viewer_Document_Files.Picture_Vectors.Vector;
   Found : array (1 .. Most_Pictures) of Natural := [others => 0];
   Count : Natural := 0;
begin
   for I in 1 .. List.Length loop
      exit when Count = Most_Pictures;
      declare
         Item : constant DC.Command := List.Element (I);
      begin
         if Item.Kind = DC.Draw_Image and then List.Is_Shown (Item) then
            declare
               A : constant Area := Area_Of (Item, Points);
            begin
               if A.Right - A.Left >= Smallest_Picture and then A.Bottom - A.Top >= Smallest_Picture then
                  Count := Count + 1;
                  Found (Count) := I;
               end if;
            end;
         end if;
      end;
   end loop;
   if Count = 0 then
      return Result;
   end if;
   declare
      DPI : constant Long_Float := Resolution (List.Page_Width, List.Page_Height);
      Pixels : constant G.Matrix := (if DPI > 0.0 then Pdflib.Rendering.Page_Transform (List, DPI) else Points);
      Surface : Pdflib.Rendering.Surface;
      Log : Pdflib.Diagnostics.Diagnostic_List;
      Code : Pdflib.Status := Pdflib.Invalid_Argument;
   begin
      if DPI > 0.0 then
         Pdflib.Rendering.Render (List, DPI, Surface, Log, Code);
      end if;
      if Code not in Pdflib.Success | Pdflib.Incomplete_Rendering or else Surface.Is_Empty then
         return Result;
      end if;
      for K in 1 .. Count loop
         declare
            Item : constant DC.Command := List.Element (Found (K));
            Place : constant Area := Area_Of (Item, Points);
            Cut : constant Area := Area_Of (Item, Pixels);
            X0 : constant Natural := Natural (Long_Float'Max (0.0, Long_Float'Floor (Cut.Left)));
            Y0 : constant Natural := Natural (Long_Float'Max (0.0, Long_Float'Floor (Cut.Top)));
            X1 : constant Integer :=
              Integer (Long_Float'Min (Long_Float (Surface.Width), Long_Float'Ceiling (Cut.Right))) - 1;
            Y1 : constant Integer :=
              Integer (Long_Float'Min (Long_Float (Surface.Height), Long_Float'Ceiling (Cut.Bottom))) - 1;
            Picture : Imagelib.Image;
            Ok : Boolean;
         begin
            if X1 >= X0 and then Y1 >= Y0 then
               Picture.Width := X1 - X0 + 1;
               Picture.Height := Y1 - Y0 + 1;
               for Y in Y0 .. Y1 loop
                  for X in X0 .. X1 loop
                     declare
                        P : constant Pdflib.Rendering.Pixel_Value := Surface.Pixel (X, Y);
                     begin
                        Picture.Pixels.Append (Ada.Streams.Stream_Element (P.R));
                        Picture.Pixels.Append (Ada.Streams.Stream_Element (P.G));
                        Picture.Pixels.Append (Ada.Streams.Stream_Element (P.B));
                        Picture.Pixels.Append (255);
                     end;
                  end loop;
               end loop;
               declare
                  Bytes : constant Imagelib.Byte_Array := Viewer_Image_Files.Encoded
                    (Picture, Viewer_Image_Files.PNG,
                     Viewer_Image_Files.Resolution (Integer'Max (36, Integer'Min (1_200, Integer (DPI)))), Ok);
                  Text : String (1 .. Bytes'Length);
               begin
                  if Ok then
                     for B in Text'Range loop
                        Text (B) :=
                          Character'Val (Natural (Bytes (Bytes'First + Ada.Streams.Stream_Element_Offset (B) - 1)));
                     end loop;
                     Result.Append
                       (Viewer_Document_Files.Picture_Data'
                          (PNG => Ada.Strings.Unbounded.To_Unbounded_String (Text), Pixel_Width => Picture.Width,
                         Pixel_Height => Picture.Height, Left => Place.Left, Top => Place.Top,
                         Width => Place.Right - Place.Left, Height => Place.Bottom - Place.Top));
                  end if;
               end;
            end if;
         end;
      end loop;
   end;
   return Result;
end Pictures_Of;
