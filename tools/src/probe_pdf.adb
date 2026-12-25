with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Strings.Wide_Wide_Unbounded;
with Ada.Text_IO; use Ada.Text_IO;
with Probe_Image;
with Check_Sources;
with Fixture_PDFs; use Fixture_PDFs;
with Pdflib; use Pdflib;
with Pdflib.Annotations;
with Pdflib.Cancellation;
with Pdflib.Colour_Profiles;
with Pdflib.Diagnostics;
with Pdflib.Display_Lists;
with Pdflib.Documents;
with Pdflib.Forms;
with Pdflib.Limits;
with Pdflib.Navigation;
with Pdflib.Pages;
with Pdflib.Rendering;
with Pdflib.Search;
with Pdflib.Security;
with Pdflib.Selection;
with Pdflib.Text;
with Project_Tools.Files; use Project_Tools.Files;

procedure Probe_PDF is
   use type Byte, Rendering.Pixel_Value;
   package R renames Rendering;
   Base : constant String := "../pdflib/tests/fixtures/";
   Doc : Documents.Document;
   List : Display_Lists.Display_List;
   Log : Diagnostics.Diagnostic_List;
   Result : Status;
   Surface, Tile : R.Surface;
   Token : aliased Cancellation.Token;

   procedure Check (OK : Boolean; Label : String) is
   begin
      if not OK then
         raise Program_Error with Label & " (" & Result'Image & ")";
      end if;
   end Check;

   procedure Close is
   begin
      Doc.Close;
      Check (not Doc.Is_Open, "close");
   end Close;

   procedure Authentication is
      Encrypted : constant String := Base & "encryption/office-calc-aes-256.pdf";
      Damaged : constant String := Base & "structure/damaged_encrypted.pdf";
   begin
      Doc.Open_File (Encrypted, Limits.Default_Profile, Result, Password => "wrong");
      Check (Result = Password_Required and then not Doc.Is_Open, "invalid password");
      Doc.Open_File (Encrypted, Limits.Default_Profile, Result, Password => "user");
      Check (Result = Success and then Security.Info (Doc).Encrypted and then not Security.Info (Doc).Owner_Access
             and then not Security.Info (Doc).Allowed.Copy
             and then not Security.Info (Doc).Allowed.Extract_For_Accessibility, "user permissions");
      Close;
      Doc.Open_File (Encrypted, Limits.Default_Profile, Result, Password => "owner");
      Check (Result = Success and then Security.Info (Doc).Owner_Access, "owner access");
      Close;
      Doc.Open_File (Damaged, Limits.Default_Profile, Result, Repair => False);
      Check (Result = Invalid_Document and then not Doc.Is_Open, "strict rejection");
      Doc.Open_File (Damaged, Limits.Default_Profile, Result);
      Check (Result = Success and then Doc.Was_Repaired and then Security.Info (Doc).Encrypted
             and then Pages.Count (Doc) = 1, "empty user password and repair");
      Close;
      Put_Line ("PASS authentication, permissions, strict rejection and repair");
   end Authentication;

   procedure Compile (Data : Byte_Array) is
   begin
      Doc.Open_Memory (Data, Limits.Default_Profile, Result, Repair => False);
      Check (Result = Success and then not Doc.Was_Repaired and then Pages.Count (Doc) = 1, "strict open");
      Doc.Set_Standard_Font_Directory ("share/fonts/urw-base35", Result);
      Check (Result = Success, "standard fonts");
      List.Build (Doc, 1, Log, Result);
      Check (Result = Success and then List.Is_Complete, "strict list");
   end Compile;

   procedure Reader is
      Page : Pages.Page_Descriptor;
      Extracted : Pdflib.Text.Extracted_Text;
      Found : Search.Search_Result;
      Outline : Navigation.Outline_List;
      Links : Navigation.Link_List;
      Annots : Annotations.Annotation_List;
      Form : Forms.Form_Info;
      Fields : Forms.Field_List;
      Source : Byte_Array := Basic;
      procedure Check_Fields is
      begin
         Navigation.Get_Outline (Doc, Outline, Log, Result);
         Check (Result = Success and then Outline.Length = 1, "outline");
         Navigation.Get_Links (Doc, 1, Links, Log, Result);
         Check (Result = Success and then Links.Length = 1, "link");
         Annotations.Get_Annotations (Doc, 1, Annots, Log, Result);
         Check (Result = Success and then Annots.Length = 2 and then not Annots.Element (2).Has_Appearance, "widget");
         Forms.Get_Fields (Doc, Form, Fields, Log, Result);
         Check (Result = Success and then Fields.Length = 1
                and then Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (Fields.Element (1).Value.Text) = "Ada",
                "form value");
      end Check_Fields;

   begin
      Compile (Source);
      Source := [others => 0];
      List.Clear;
      List.Build (Doc, 1, Log, Result);
      Check (Result = Success, "memory source survives caller mutation");
      Pages.Get (Doc, 1, Page, Result);
      Check (Result = Success and then Page.Width = 200.0 and then Page.Height = 160.0, "page geometry");
      Pdflib.Text.Extract (List, Extracted, Log, Result);
      Check (Result = Success and then Extracted.Cluster_Count >= 6, "extract");
      Check (Selection.Hit_Test (Extracted, Extracted.Cluster (1).Box (1)).Found
             and then Selection.Range_Text (Extracted, 1, 7) = "Reader"
             and then Selection.Range_Quads (Extracted, 1, 7)'Length = 6, "selection");
      Search.Find (Doc, "Reader", 1, 1, Found, Log, Result);
      Check (Result = Success and then Found.Match_Count = 1 and then Found.Quad_Count (1) > 0, "search");
      Check_Fields;
      Close;
      R.Render (List, 72.0, Surface, Log, Result);
      Check (Result = Success and then (for some Y in 112 .. 137 =>
               (for some X in 12 .. 50 => Surface.Pixel (X, Y).R < 128)), "widget fallback ink after close");
      R.Thumbnail (List, 64, 64, Tile, Log, Result);
      Check (Result = Success and then Tile.Width = 64 and then Tile.Height in 51 .. 52, "thumbnail");
      Cancellation.Request (Token);
      R.Render (List, 72.0, Tile, Log, Result, Cancel => Token'Unchecked_Access);
      Check (Result = Cancelled, "cancel");
      Put_Line ("PASS memory ownership, text, search, selection, links, outline, widget, thumbnail and cancellation");
   end Reader;

   procedure Appearance is
   begin
      Compile (Fixed);
      Close;
      R.Render (List, 144.0, Surface, Log, Result);
      Check (Result = Success and then Surface.Width = 200 and then Surface.Height = 200, "fixed rendering");
      for Y in 0 .. 199 loop
         for X in 0 .. 199 loop
            Check (Surface.Pixel (X, Y) = (if X in 40 .. 59 and then Y in 20 .. 29
                                           then R.Pixel_Value'(255, 0, 0, 255) else (others => 255)), "fixed bounds");
         end loop;
      end loop;
      Put_Line ("PASS NoZoom and NoRotate at 144 dpi");
   end Appearance;

   procedure Codec (JPX : Boolean) is
      Stem : constant String := Base & (if JPX then "jpx/pillow-gray-53-lrcp" else "jbig2/generic-arith-template-0");
      Expected : constant String := Read_Raw_File (Stem & (if JPX then ".oracle.gray" else ".expected"));
      Page : Pages.Page_Descriptor;
      W : constant Positive := (if JPX then 60 else 44);
      H : constant Positive := (if JPX then 42 else 27);
      procedure Check_Pixels is
      begin
         for Y in 0 .. H - 1 loop
            for X in 0 .. W - 1 loop
               declare
                  Gray : constant Byte :=
                    (if JPX then Character'Pos (Expected (1 + Y * W + X))
                     elsif Character'Pos (Expected (1 + Y * 6 + X / 8)) / 2 ** (7 - X mod 8) mod 2 = 1 then 0
                     else 255);
               begin
                  Check (Surface.Pixel (X, Y) = (Gray, Gray, Gray, 255), "codec oracle");
                  if X >= 3 and then Y >= 5 then
                     Check (Tile.Pixel (X - 3, Y - 5) = Surface.Pixel (X, Y), "tile alignment");
                  end if;
               end;
            end loop;
         end loop;
      end Check_Pixels;

      procedure Check_JPX_Limits is
      begin
         declare
            Small : Limits.Limit_Profile := Limits.Default_Profile;
         begin
            Small.Image_Decoded_Bytes := 1024;
            Doc.Open_Memory (Scan (Read_Raw_File (Stem & ".j2k"), True), Small, Result, Repair => False);
            Check (Result = Success, "limited context");
            List.Build (Doc, 1, Log, Result);
            Check (Result = Resource_Limit_Exceeded and then not List.Is_Built, "JPX decoder byte ceiling");
            Close;
         end;
         Compile (Masked (Read_Raw_File (Stem & ".j2k")));
         List.Build (Doc, 1, Log, Result, Image_Resolution => 0.25);
         Check (Result = Success and then List.Image (1).Width = 60, "masked grid retained");
         R.Thumbnail (List, 15, 11, Tile, Log, Result);
         Check (Result = Success and then Tile.Width <= 15 and then Tile.Height <= 11, "masked thumbnail");
         Close;
      end Check_JPX_Limits;

   begin
      Compile (Scan (Read_Raw_File (Stem & (if JPX then ".j2k" else ".jb2")), JPX));
      Pages.Get (Doc, 1, Page, Result);
      Check (Result = Success, "scan page");
      R.Render (List, 72.0, Surface, Log, Result);
      Check (Result = Success and then Surface.Width = W and then Surface.Height = H, "scan");
      R.Render_Tile (List, Pages.Device_Transform (Page, 72.0), (3, 5, W - 3, H - 5), Tile, Log, Result);
      Check (Result = Success, "tile");
      Check_Pixels;
      List.Build (Doc, 1, Log, Result, Image_Resolution => 0.5);
      Check (Result = Success and then List.Image_Count = 1
             and then (not JPX or else List.Image (1).Width = 30), "resolution hint");
      Close;
      if JPX then
         Check_JPX_Limits;
      end if;
      Put_Line ("PASS " & Stem & " pixels and tile");
   end Codec;

   procedure Profile is
      Path : constant String := Ada.Environment_Variables.Value ("PDF_VIEWER_TEST_ICC", "/usr/share/color/icc/colord/"
                                                                 & "sRGB.icc");
      Output : Colour_Profiles.Output_Profile;
   begin
      Check (Ada.Directories.Size (Path) in 1 .. 16_777_216, "ICC size");
      Colour_Profiles.Load (Bytes (Read_Raw_File (Path)), Colour_Profiles.Relative_Colorimetric, Output, Result);
      Check (Result = Success and then Colour_Profiles.Is_Set (Output), "RGB output profile");
      R.Render (List, 72.0, Tile, Log, Result, (Output => Output, others => <>));
      Check (Result = Success and then Tile.Pixel (0, 0).A = 255, "ICC render");
      Put_Line ("PASS caller RGB output profile");
   end Profile;
begin
   Authentication;
   Reader;
   Appearance;
   Codec (False);
   Codec (True);
   Profile;
   Check_Sources;
   Put_Line ("PASS opened-source digest, mutation, replacement and reopen");
   Probe_Image (Surface);
end Probe_PDF;
