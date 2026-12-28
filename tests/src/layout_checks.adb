with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Ada.Streams;
with Interfaces;
with Viewer_Highlights;
with Viewer_Measure;
with Viewer_Drawings;
with Viewer_State;
with Viewer_Magnifier;
with Viewer_Speech;
with Viewer_Snapshots;
with Imagelib;
with Hostkit;
with Hostkit.Host;
with Ada.Strings.Unbounded;
with Viewer_Text;
with Viewer_Images;
with Guikit.Draw;
with Guikit.Shared_Bytes;
with Ada.Directories;
with AUnit.Assertions; use AUnit.Assertions;
with Viewer_Layout; use Viewer_Layout;
with Viewer_Sessions; use Viewer_Sessions;
with Fixture_PDFs;
with Pdflib; use Pdflib;
with Pdflib.Pages;
with Pdflib.Documents;
with Pdflib.Display_Lists;
with Pdflib.Geometry; use Pdflib.Geometry;
with Pdflib.Limits;
with Pdflib.Rendering; use Pdflib.Rendering;
with Pdflib.Text;
with Pdflib.Diagnostics;
with Ada.Real_Time; use Ada.Real_Time;

procedure Layout_Checks is
   Page : Pages.Page_Descriptor := (Width => 600.0, Height => 300.0, others => <>);
   Item : Placement;
   Result : Status;
   Index : Page_Index;
   Pointer : constant Point := (73.75, 140.125);
   App : Controller;
   Id : Session_Id;
   Request : Tile_Request;
   Store : Viewer_Images.Cache;
   First_Serial : Natural := 0;
   Calls : Natural := 0;
   Root : constant String := (if Ada.Directories.Exists ("share/fonts") then "" else "../");

   procedure Check_Ink is
      use type Interfaces.Unsigned_8;
      Boxes : Viewer_Text.Regions.Vector;
      Images : Guikit.Draw.Image_Quad_Vectors.Vector;
      Capped : Boolean;
      Red : constant array (0 .. 3) of Interfaces.Unsigned_8 := [255, 52, 75, 244];
      Mapping : constant Placement := (Origin => (0.0, 0.0), others => <>);
   begin
      for I in Red'Range loop
         declare
            X : constant Long_Float := Long_Float (4 * I);
         begin
            Boxes.Append (Viewer_Text.Region'(1, [(X, 0.0), (X + 3.0, 0.0), (X + 3.0, 2.0), (X, 2.0)]));
         end;
      end loop;
      Viewer_Highlights.Draw (Boxes, 1, Mapping, (0, 0, 16, 8), Images, Capped, 1, [0, 1, 2, 3]);
      Assert (not Capped and then Images.Last_Index = 1, "palette shares a tile");
      for I in Red'Range loop
         Assert (Images (1).Pixels.Element (16 * I + 1) = Red (I)
                 and then Images (1).Pixels.Element (16 * I + 4) = 105
                 and then Images (1).Pixels.Element (16 * I + 16) = 0, "quad tint and transparent gap");
      end loop;
   end Check_Ink;

   procedure Display
     (Version : Stamp; Request : Tile_Request; Page : Pages.Page_Descriptor; Mapping : Placement; Image : Surface;
      Outcome : Status; Quality : Diagnostics.Quality_Flags; Fixed : Boolean)
   is
      pragma Unreferenced (Quality, Fixed);
      Area : constant Pixel_Rectangle := Tile (Mapping, Request.Column, Request.Row);
   begin
      Assert (Outcome = Success and then Page.Index = Request.Page and then Version.Id = Id, "accepted tile");
      Assert (Image.Area = Area and then Image.Stride = Area.Width * 4, "exact device area");
      declare
         Images : Guikit.Draw.Image_Quad_Vectors.Vector;
         Code : Status;
      begin
         Viewer_Images.Put (Store, Version, Request, Image, Outcome, Code);
         Assert (Code = Success, "image conversion");
         Viewer_Images.Emit (Store, Version, Request, 0, 0, (0, 0, 512, 512), Images, Code);
         Assert (Code = Success and then Images.Last_Index = 1, "one tile");
         if Calls = 0 then
            First_Serial := Images (1).Pixels.Serial;
         elsif Calls = 1 then
            Assert (First_Serial = Images (1).Pixels.Serial, "reuse upload identity");
         end if;
      end;
      Calls := Calls + 1;
   end Display;

   procedure Fetch is
      Before : constant Natural := Calls;
      Deadline : constant Time := Clock + Seconds (30);
   begin
      Request_Tile (App, Id, Request, Result);
      Assert (Result = Success, "tile admission");
      while Pending (App) > 0 loop
         Poll (App, Display => Display'Access);
         Assert (Clock < Deadline, "tile timeout");
         delay 0.001;
      end loop;
      Assert (Calls = Before + 1, "delivery " & Inspect (App, Id).Result'Image);
   end Fetch;
   procedure Check_Transforms is
   begin
      for I in 0 .. 3 loop
         declare
            Turn : constant Rotation := I * 90;
            P, A : Point;
         begin
            Place (Page, 1.0, 1.25, Turn, Item, Result);
            Assert (Result = Success and then Item.Width = (if I mod 2 = 0 then 1000 else 500), "extent");
            for X in 0 .. 1 loop
               for Y in 0 .. 1 loop
                  A := (Long_Float (X) * Page.Width, Long_Float (Y) * Page.Height);
                  P := Inverse (Item, Forward (Item, A));
                  Assert (abs (P.X - A.X) < 1.0E-8 and then abs (P.Y - A.Y) < 1.0E-8, "corner inverse");
               end loop;
            end loop;
            A := Inverse (Item, Pointer);
            Place (Page, 2.125, 1.75, Turn, Item, Result);
            Anchor (Item, A, Pointer);
            P := Forward (Item, A);
            Assert (abs (P.X - Pointer.X) < 1.0E-8 and then abs (P.Y - Pointer.Y) < 1.0E-8, "zoom anchor");
         end;
      end loop;
      Assert (Fit (Page, 0, 800, 400) = 1.0 and then Fit (Page, 90, 800, 400) = 0.5, "fit");
      Place (Page, 1.0, 1.25, 0, Item, Result);
      Assert (Tile (Item, 1, 0) = (512, 0, 488, 500) and then Tile (Item, Natural'Last, 0).Width = 0, "edge");
      Item.Height := 100_000;
   end Check_Transforms;

   --  Distances, their text and the bar drawn between two measured points.
   --  The bottom bar's zoom slider spans the zooms on a logarithmic scale: its ends are the least and the most,
   --  its middle their geometric mean, and a zoom put on it comes back from where it sits.
   procedure Check_Slider is
      Track : constant := 136;
   begin
      Assert (Slider_Offset (Zoom'First, Track) = 0 and then Slider_Offset (Zoom'Last, Track) = Track,
              "slider ends");
      Assert (Slider_Zoom (-5, Track) = Zoom'First and then Slider_Zoom (Track + 9, Track) = Zoom'Last,
              "slider off its track");
      Assert (abs (Slider_Zoom (Track / 2, Track) - 0.89) < 0.005,
              "slider middle" & Slider_Zoom (Track / 2, Track)'Image);
      Assert (abs (Slider_Zoom (Slider_Offset (1.0, Track), Track) - 1.0) < 0.05, "slider round trip");
      Assert (Slider_Offset (2.0, Track) > Slider_Offset (1.0, Track), "slider order");
   end Check_Slider;
   procedure Check_Measure is
      function Near (A, B : Point) return Boolean is (abs (A.X - B.X) < 1.0E-6 and then abs (A.Y - B.Y) < 1.0E-6);
   begin
      Assert (abs (Viewer_Measure.Distance ((10.0, 10.0), (13.0, 14.0)) - 5.0) < 1.0E-9, "distance");
      Assert (Viewer_Measure.Decimal (12.34, ".") = "12.3" and then Viewer_Measure.Decimal (0.96, ",") = "1,0"
              and then Viewer_Measure.Decimal (-3.0, ".") = "0.0", "one decimal");
      for I in 0 .. 3 loop
         Place (Page, 1.0, 1.25, I * 90, Item, Result);
         declare
            From : constant Point := (100.0, 50.0);
            To : constant Point := (400.0, 50.0);
            Bar : constant Pdflib.Text.Quad := Viewer_Measure.Bar (Item, From, To, 2.0);
            Dot : constant Pdflib.Text.Quad := Viewer_Measure.Bar (Item, From, From, 2.0);
            A : constant Point := Forward (Item, From);
            B : constant Point := Forward (Item, To);
            Span : constant Long_Float := Viewer_Measure.Distance (A, B);
            Along : constant Point := ((B.X - A.X) / Span, (B.Y - A.Y) / Span);
         begin
            Assert (Near (Forward (Item, Bar (1)), (A.X - 2.0 * Along.X - 2.0 * Along.Y, A.Y - 2.0 * Along.Y
                                                    + 2.0 * Along.X)), "bar starts before the first point");
            Assert (Near (Forward (Item, Bar (3)), (B.X + 2.0 * Along.X + 2.0 * Along.Y, B.Y + 2.0 * Along.Y
                                                    - 2.0 * Along.X)), "bar ends after the second point");
            Assert (Near (Forward (Item, Dot (1)), (A.X - 2.0, A.Y + 2.0))
                    and then Near (Forward (Item, Dot (3)), (A.X + 2.0, A.Y - 2.0)), "dot around one point");
         end;
      end loop;
   end Check_Measure;

   --  The lens doubles the images under the pointer about it and stays
   --  inside the document area.
   procedure Check_Magnifier is
      use Guikit.Draw;
      Area : constant Image_Rectangle := (100, 50, 800, 600);
      Page : Image_Quad_Vectors.Vector;
      Pixel : Guikit.Shared_Bytes.Byte_Vectors.Vector;
   begin
      Assert (Viewer_Magnifier.Lens (90, 300, 200, Area).Width = 0, "no lens outside the area");
      declare
         Zoom_To, Density : Long_Float;
         Possible : Boolean;
      begin
         Viewer_Magnifier.Doubled (2.0, 1.5, 8.0, 16.0, Zoom_To, Density, Possible);
         Assert (Possible and then Zoom_To = 4.0 and then Density = 1.5, "a lens at twice the zoom");
         Viewer_Magnifier.Doubled (8.0, 1.5, 8.0, 16.0, Zoom_To, Density, Possible);
         Assert (Possible and then Zoom_To = 8.0 and then Density = 3.0, "past the zoom limit, twice the density");
         Viewer_Magnifier.Doubled (8.0, 16.0, 8.0, 16.0, Zoom_To, Density, Possible);
         Assert (not Possible, "neither can double");
      end;
      Assert (Viewer_Magnifier.Lens (120, 300, 200, Area) = (100, 200, 120, 200), "lens kept inside the area");
      for I in 1 .. 4 loop
         Pixel.Append (255);
      end loop;
      Page.Append (Image_Quad'(Guikit.Shared_Bytes.To_Shared (Pixel), 1, 1, (100, 50, 400, 400), Area));
      Page.Append (Image_Quad'(Guikit.Shared_Bytes.To_Shared (Pixel), 1, 1, (700, 500, 50, 50), Area));
      Viewer_Magnifier.Draw (Page, 1, 300, 200, 200, Area, 2);
      Assert (Page.Last_Index = 4, "frame and one repeated image" & Page.Last_Index'Image);
      Assert (Page (3).Destination = (198, 98, 204, 204), "frame around the lens");
      Assert (Page (4).Destination = (-100, -100, 800, 800), "image doubled about the pointer");
      Assert (Page (4).Clip = (200, 100, 200, 200), "image clipped to the lens");
      declare
         use type Viewer_Magnifier.Cell_Range;
         Lens : constant Image_Rectangle := Viewer_Magnifier.Lens (360, 300, 200, Area);
      begin
         Assert (Viewer_Magnifier.Cells ((200, 100, 200, 200), 300, 200, (100, 50, 400, 400), 512)
                 = (True, 0, 0, 0, 0, -100, -100), "one sharp tile");
         Assert (Lens = (260, 200, 200, 200) and then Viewer_Magnifier.Cells (Lens, 360, 300, (100, 50, 400, 400), 512)
                 = (True, 0, 1, 0, 1, -160, -200), "lens across four sharp tiles");
         Assert (not Viewer_Magnifier.Cells (Lens, 360, 300, (700, 50, 50, 50), 512).Found, "page outside the lens");
      end;
   end Check_Magnifier;

   --  The speech command for each system keeps the text one argument and
   --  within the system's limit.
   --  A copied region takes the frame's pixels, scaled and blended over
   --  white, and the clipboard program suits the session.
   procedure Check_Snapshot is
      use Guikit.Draw;
      use Ada.Strings.Unbounded;
      use type Ada.Streams.Stream_Element;
      Pixels : Guikit.Shared_Bytes.Byte_Vectors.Vector;
      Images : Image_Quad_Vectors.Vector;
      Picture : Imagelib.Image;
      Program : Unbounded_String;
      Arguments : Hostkit.String_Vectors.Vector;
      From_Input : Boolean;
      function At_Pixel (X, Y, Channel : Natural) return Ada.Streams.Stream_Element is
        (Picture.Pixels.Element ((Y * Picture.Width + X) * 4 + Channel));
   begin
      --  A red pixel and a half-transparent blue one, stretched to 4 x 2.
      Pixels.Append (255);
      Pixels.Append (0, 2);
      Pixels.Append (255);
      Pixels.Append (0, 2);
      Pixels.Append (255);
      Pixels.Append (128);
      Images.Append (Image_Quad'(Guikit.Shared_Bytes.To_Shared (Pixels), 2, 1, (10, 10, 4, 2), (0, 0, 100, 100)));
      Picture := Viewer_Snapshots.Compose (Images, (9, 10, 6, 2));
      Assert (Picture.Width = 6 and then Picture.Height = 2, "region size");
      Assert (At_Pixel (0, 0, 0) = 255 and then At_Pixel (0, 0, 2) = 255, "white outside the images");
      Assert (At_Pixel (1, 1, 0) = 255 and then At_Pixel (1, 1, 1) = 0, "scaled red");
      Assert (At_Pixel (4, 0, 0) in 126 .. 128 and then At_Pixel (4, 0, 2) = 255 and then At_Pixel (4, 0, 3) = 255,
              "blue blended over white, opaque");
      Assert (Viewer_Snapshots.Command (Hostkit.Host.Linux, True, True, "/p.png", Program, Arguments, From_Input)
              and then Program = "wl-copy" and then From_Input and then Arguments.Last_Index = 2, "Wayland");
      Assert (Viewer_Snapshots.Command (Hostkit.Host.Linux, False, True, "/p.png", Program, Arguments, From_Input)
              and then Program = "xclip" and then not From_Input and then Arguments (6) = "/p.png", "X11");
      Assert (Viewer_Snapshots.Command (Hostkit.Host.MacOS, False, False, "/p'.png", Program, Arguments, From_Input)
              and then Arguments (Arguments.Last_Index) = "/p'.png", "macOS path as an argument");
      Assert (not Viewer_Snapshots.Command (Hostkit.Host.Linux, False, False, "/p.png", Program, Arguments,
                                            From_Input)
              and then not Viewer_Snapshots.Command (Hostkit.Host.Windows, False, False, "/p.png", Program,
                                                     Arguments, From_Input), "no clipboard program");
   end Check_Snapshot;

   procedure Check_Speech is
      use Ada.Strings.Unbounded;
      Program : Unbounded_String;
      Arguments : Hostkit.String_Vectors.Vector;
      E_Acute : constant String := Character'Val (16#C3#) & Character'Val (16#A9#);
   begin
      Assert (Viewer_Speech.Shorten ("ab" & E_Acute, 3) = "ab" and then Viewer_Speech.Shorten ("ab" & E_Acute, 4)
              = "ab" & E_Acute, "whole characters only");
      Assert (Viewer_Speech.Command (Hostkit.Host.Linux, "-rf now", Program, Arguments)
              and then Program = "spd-say" and then Arguments.Last_Index = 2
              and then Arguments (1) = "--" and then Arguments (2) = "-rf now", "Linux speech");
      Assert (Viewer_Speech.Command (Hostkit.Host.MacOS, "Hi", Program, Arguments)
              and then Program = "/usr/bin/say" and then Arguments (2) = "Hi", "macOS speech");
      Assert (not Viewer_Speech.Command (Hostkit.Host.Windows, "Hi", Program, Arguments), "no Windows speech");
      Assert (Viewer_Speech.Command (Hostkit.Host.Linux, [1 .. 20_000 => 'a'], Program, Arguments)
              and then Length (Arguments (2)) = Viewer_Speech.Most_Bytes, "long text shortened");
      Assert (not Viewer_Speech.Command (Hostkit.Host.Unsupported, "Hi", Program, Arguments), "no speech");
   end Check_Speech;

   procedure Check_Index is
   begin
      for I in 1 .. 50_000 loop
         Append (Index, Item, 10, Result);
         Assert (Result = Success, "page indexing");
      end loop;
      Assert (Height (Index) = 5_000_500_000 and then Locate (Index, Height (Index) - 1) = 50_000
              and then Locate (Index, Height (Index)) = 0 and then Locate (Index, 100_010) = 2, "large offsets");
      Assert (Origin (Index, 2, 1200, 100_010) = (100.0, 10.0), "page centering");
      Append (Index, Item, 0, Result);
      Assert (Result = Resource_Limit_Exceeded, "index limit");
      Reset (Index);
      Page.Width := 1.0E12;
      Place (Page, 8.0, 2.0, 0, Item, Result);
      Assert (Result /= Success, "unrepresentable width");
   end Check_Index;

   procedure Check_Rendering is
   begin
      declare
         Doc : Documents.Document;
         List : Display_Lists.Display_List;
         Log : Diagnostics.Diagnostic_List;
         Whole, Part : Surface;
         Area : Pixel_Rectangle;
         procedure Check_Rotations is
         begin
            Doc.Open_Memory (Fixture_PDFs.Mixed, Limits.Default_Profile, Result);
            Assert (Result = Success and then Pages.Count (Doc) = 4, "four rotations");
            for I in 0 .. 3 loop
               Pages.Get (Doc, I + 1, Page, Log, Result);
               Assert (Result = Success and then Page.User_Unit = 2.0 and then Page.Rotation = I * 90
                       and then Page.Width = (if I mod 2 = 0 then 400.0 else 600.0),
                       "negative crop and physical extent");
               for J in 0 .. 3 loop
                  Place (Page, 0.875, 1.25, J * 90, Item, Result);
                  declare
                     P : constant Point := Apply (Page.To_Canonical, (-40.0, 100.0));
                     Q : constant Point := Apply (Page.From_Canonical, Inverse (Item, Forward (Item, P)));
                  begin
                     Assert (abs (Q.X + 40.0) < 1.0E-7 and then abs (Q.Y - 100.0) < 1.0E-7, "all rotation pairs");
                  end;
               end loop;
            end loop;
            Doc.Close;
         end Check_Rotations;

      begin

         Check_Rotations;
         Doc.Open_Memory (Fixture_PDFs.Basic, Limits.Default_Profile, Result);
         List.Build (Doc, 1, Log, Result);
         Assert (Result /= Success and then not List.Is_Built, "strict font failure");
         List.Build (Doc, 1, Log, Result, Mode => Display_Lists.Best_Effort);
         Assert (Result = Incomplete_Rendering and then not List.Is_Complete, "incomplete flagged");
         Doc.Close;
         Doc.Open_Memory (Fixture_PDFs.Fixed, Limits.Default_Profile, Result);
         Pages.Get (Doc, 1, Page, Log, Result);
         Assert (Result = Success and then Page.Rotation = 90, "intrinsic rotation");
         List.Build (Doc, 1, Log, Result);
         for Turn in 0 .. 3 loop
            Place (Page, 4.0, 1.25, Turn * 90, Item, Result);
            Render_Tile (List, Item.Device, (0, 0, Item.Width, Item.Height), Whole, Log, Result);
            Assert (Result = Success, "rotated reference");
            for Row in 0 .. 1 loop
               for Col in 0 .. 1 loop
                  Area := Tile (Item, Col, Row);
                  Render_Tile (List, Item.Device, Area, Part, Log, Result);
                  Assert (Result = Success, "rotated tile");
                  for Y in 0 .. Area.Height - 1 loop
                     for X in 0 .. Area.Width - 1 loop
                        Assert (Part.Pixel (X, Y) = Whole.Pixel (Area.X + X, Area.Y + Y), "tile seam");
                     end loop;
                  end loop;
               end loop;
            end loop;
         end loop;
      end;
   end Check_Rendering;

   procedure Check_Cache is
   begin
      Start (App, Root & "share/fonts/urw-base35", Result);
      Open (App, Root & "../pdflib/tests/fixtures/encryption/office-calc-plain.pdf", Id, Result);
      while Pending (App) > 0 loop
         Poll (App);
         delay 0.001;
      end loop;
      Request.Reduced := True;
      Fetch;
      Move_View (App, Id);
      Fetch;
      Assert (Resources (App).Tile_Hits = 1, "reuse across pan");
      Request.Reduced := False;
      Fetch;
      Assert (Resources (App).List_Hits = 0, "promote by rebuilding");
      Request.Factor := 1.5;
      Fetch;
      Assert (Resources (App).List_Hits = 1 and then Resources (App).Resident_Tiles = 3, "full list at new zoom");
      Request.Turn := 90;
      Fetch;
      Assert (Resources (App).Resident_Tiles = 4, "rotation key");
      Request.Factor := 0.1;
      Request.Samples := Aliased_1x1;
      for I in 1 .. 45 loop
         Request.Factor := 0.1 + Long_Float (I) / 1000.0;
         Fetch;
      end loop;
      Assert (Resources (App).Resident_Tiles = 40, "bounded LRU");
      Viewer_Images.Retire (Store, Id);
      Close (App, Id);
      Assert (Resources (App).Resident_Tiles = 0 and then Resources (App).Library_Bytes = 0, "cache retirement");
      Shutdown (App);
   end Check_Cache;

   --  A drag makes a drawing; its outline is bars along its lines.
   procedure Check_Drawings is
      use type Viewer_State.Mark_Kind;
      Pen : Viewer_Drawings.Draft := (Active => True, Tool => Viewer_State.Ink, others => <>);
      Drawn : Viewer_State.Mark;
      Ready : Boolean;
      Bars : Viewer_Text.Regions.Vector;
   begin
      Viewer_Drawings.Press (Pen, 2, (10.0, 10.0));
      Viewer_Drawings.Drag (Pen, (10.5, 10.0));
      Viewer_Drawings.Drag (Pen, (20.0, 10.0));
      Viewer_Drawings.Release (Pen, (20.0, 30.0), Drawn, Ready);
      Assert (Ready and then Drawn.Kind = Viewer_State.Ink and then Drawn.Page = 2 and then Pen.Page = 0
              and then Drawn.Strokes (1).Last_Index = 3, "ink keeps points a spacing apart");
      Pen.Tool := Viewer_State.Rectangle;
      Viewer_Drawings.Press (Pen, 1, (10.0, 10.0));
      Viewer_Drawings.Drag (Pen, (30.0, 10.0));
      Viewer_Drawings.Release (Pen, (30.0, 10.5), Drawn, Ready);
      Assert (not Ready, "a flat rectangle is no drawing");
      Viewer_Drawings.Release (Pen, (40.0, 40.0), Drawn, Ready);
      Assert (not Ready, "a release without a press");
      Viewer_Drawings.Press (Pen, 1, (10.0, 10.0));
      Viewer_Drawings.Release (Pen, (40.0, 50.0), Drawn, Ready);
      Assert (Ready and then Drawn.Strokes (1).Last_Index = 2 and then Drawn.Strokes (1) (2) = (40.0, 50.0),
              "two corners");
      Place (Page, 1.0, 1.0, 0, Item, Result);
      Viewer_Drawings.Outline (Viewer_State.Rectangle, Drawn.Strokes, 1, Item, 1.5, Bars, 100);
      Assert (Bars.Last_Index = 4 and then (for all B of Bars => B.Page = 1), "four sides");
      Viewer_Drawings.Outline (Viewer_State.Ellipse, Drawn.Strokes, 1, Item, 1.5, Bars, 100);
      Assert (Bars.Last_Index = 36, "an ellipse of segments");
      Viewer_Drawings.Outline (Viewer_State.Ellipse, Drawn.Strokes, 1, Item, 1.5, Bars, 3);
      Assert (Bars.Last_Index = 39, "room is respected");
      Pen := (Active => True, Tool => Viewer_State.Arrow, Color => 5, Width => 4, others => <>);
      Viewer_Drawings.Press (Pen, 1, (10.0, 10.0));
      Viewer_Drawings.Release (Pen, (40.0, 10.0), Drawn, Ready);
      Assert (Ready and then Drawn.Kind = Viewer_State.Arrow and then Drawn.Color = 5 and then Drawn.Width = 4,
              "a flat arrow with the pen's colour and width");
      Viewer_Drawings.Outline (Viewer_State.Arrow, Drawn.Strokes, 1, Item, 1.5, Bars, 100, 4.0);
      Assert (Bars.Last_Index = 42, "a shaft and two sides of the head");
      Viewer_Drawings.Press (Pen, 1, (10.0, 10.0));
      Viewer_Drawings.Release (Pen, (10.4, 10.4), Drawn, Ready);
      Assert (not Ready, "an arrow shorter than a point");
      Assert (Viewer_Drawings.Next_Width (1) = 2 and then Viewer_Drawings.Next_Width (4) = 8
              and then Viewer_Drawings.Next_Width (8) = 1, "pen widths in turn");
   end Check_Drawings;

   --  Clicks add a polygon's corners on one page; one near the first corner closes it.
   procedure Check_Polygon is
      use type Viewer_State.Mark_Kind;
      Pen : Viewer_Drawings.Draft := (Active => True, Tool => Viewer_State.Polygon, others => <>);
      Drawn : Viewer_State.Mark;
      Ready : Boolean;
      Bars : Viewer_Text.Regions.Vector;
   begin
      Viewer_Drawings.Press (Pen, 1, (10.0, 10.0));
      Viewer_Drawings.Press (Pen, 1, (50.0, 10.0));
      Assert (not Viewer_Drawings.Closes (Pen, 1, (10.5, 10.5), 2.0), "two corners do not close");
      Viewer_Drawings.Drag (Pen, (60.0, 10.0));
      Viewer_Drawings.Press (Pen, 1, (30.0, 40.0));
      Assert (Pen.Points.Last_Index = 3 and then Pen.Points (2) = (60.0, 10.0), "a drag moves the newest corner");
      Assert (Viewer_Drawings.Closes (Pen, 1, (10.5, 10.5), 2.0)
              and then not Viewer_Drawings.Closes (Pen, 1, (20.0, 20.0), 2.0)
              and then not Viewer_Drawings.Closes (Pen, 2, (10.5, 10.5), 2.0), "the first corner closes");
      Viewer_Drawings.Close_Polygon (Pen, Drawn, Ready);
      Assert (Ready and then Drawn.Kind = Viewer_State.Polygon and then Drawn.Page = 1 and then Pen.Page = 0
              and then Drawn.Strokes (1).Last_Index = 3, "a triangle");
      Place (Page, 1.0, 1.0, 0, Item, Result);
      Viewer_Drawings.Outline (Viewer_State.Polygon, Drawn.Strokes, 1, Item, 1.5, Bars, 100);
      Assert (Bars.Last_Index = 3, "three sides" & Bars.Last_Index'Image);
      Viewer_Drawings.Press (Pen, 2, (10.0, 10.0));
      Viewer_Drawings.Press (Pen, 1, (10.0, 10.0));
      Assert (Pen.Page = 1 and then Pen.Points.Last_Index = 1, "another page starts again");
      Viewer_Drawings.Press (Pen, 1, (20.0, 10.0));
      Viewer_Drawings.Close_Polygon (Pen, Drawn, Ready);
      Assert (not Ready, "two corners are no polygon");
   end Check_Polygon;

   --  Ink is drawn along the curve that annotated copies draw: through (40, 32.5), not the turn at (40, 40).
   procedure Check_Smoothed is
      Stroke : Viewer_State.Point_Lists.Vector;
      Curve : Viewer_State.Point_Lists.Vector;
   begin
      Stroke.Append (Pdflib.Geometry.Point'(10.0, 10.0));
      Stroke.Append (Pdflib.Geometry.Point'(40.0, 40.0));
      Stroke.Append (Pdflib.Geometry.Point'(70.0, 10.0));
      Curve := Viewer_Drawings.Smoothed (Stroke);
      Assert (Natural (Curve.Length) = 7 and then Curve (1) = (10.0, 10.0) and then Curve (2) = (25.0, 25.0)
              and then Curve (4) = (40.0, 32.5) and then Curve (6) = (55.0, 25.0) and then Curve (7) = (70.0, 10.0)
              and then not Curve.Contains ((40.0, 40.0)), "ink along the curve through the midpoints");
   end Check_Smoothed;

   --  A side resizes one way only, from the side across.
   procedure Check_Sides (Box : Viewer_State.Mark) is
      use Viewer_Drawings;
      Moved : Viewer_State.Mark;
   begin
      Moved := Adjusted (Box, Right_Side, (40.0, 20.0), (60.0, 99.0));
      Assert (Moved.Strokes (1) (1) = (10.0, 10.0) and then Moved.Strokes (1) (2) = (60.0, 30.0),
              "resized across from the other side only");
      Moved := Adjusted (Box, Bottom_Side, (25.0, 10.0), (0.0, 0.0));
      Assert (Moved.Strokes (1) (1) = (10.0, 0.0) and then Moved.Strokes (1) (2) = (40.0, 30.0),
              "resized down from the top side only");
   end Check_Sides;

   --  A drawing is held by a corner or inside, moves and resizes, and text box text wraps.
   procedure Check_Adjusting is
      use Viewer_Drawings;
      Box : Viewer_State.Mark := (Kind => Viewer_State.Rectangle, Page => 1, Anchor => (10.0, 10.0), others => <>);
      Ink : Viewer_State.Mark := (Kind => Viewer_State.Ink, Page => 2, others => <>);
      Marks : Viewer_State.Marks.Vector;
      Lines : Line_Lists.Vector;
      Corners : Viewer_State.Point_Lists.Vector;
      Moved : Viewer_State.Mark;
   begin
      Corners.Append (Pdflib.Geometry.Point'(10.0, 10.0));
      Corners.Append (Pdflib.Geometry.Point'(40.0, 30.0));
      Box.Strokes.Append (Corners);
      Ink.Strokes.Append (Viewer_State.Point_Lists.To_Vector ((15.0, 15.0), 1));
      Assert (Grip_At (Box, (40.5, 30.5), 2.0) = Upper_Right and then Grip_At (Box, (25.0, 20.0), 2.0) = Inside
              and then Grip_At (Box, (25.0, 31.5), 2.0) = Top_Side and then Grip_At (Box, (9.0, 20.0), 2.0) = Left_Side
              and then Grip_At (Box, (25.0, 33.5), 2.0) = None and then Grip_At (Box, (50.0, 50.0), 2.0) = None,
              "corners, sides, inside and outside");
      Check_Sides (Box);
      Check_Smoothed;
      Moved := Adjusted (Box, Inside, (25.0, 20.0), (35.0, 25.0));
      Assert (Moved.Strokes (1) (2) = (50.0, 35.0) and then Moved.Anchor = (20.0, 15.0), "moved");
      Moved := Adjusted (Box, Upper_Right, (40.0, 30.0), (70.0, 50.0));
      Assert (Moved.Strokes (1) (1) = (10.0, 10.0) and then Moved.Strokes (1) (2) = (70.0, 50.0),
              "resized from the opposite corner");
      Moved := Adjusted (Box, Upper_Right, (40.0, 30.0), (10.0, 30.0));
      Assert (Moved.Strokes (1) (2).X = 11.0, "at least a point across");
      Moved := Adjusted (Box, Upper_Right, (40.0, 30.0), (0.0, 0.0));
      Assert (Extent (Moved).Upper_Right.X >= 9.0, "dragged past the opposite corner");
      Marks.Append (Box);
      Marks.Append (Ink);
      Marks.Append (Box);
      Assert (Drawing_At (Marks, 1, (25.0, 20.0), 2.0) = 3 and then Drawing_At (Marks, 2, (15.0, 15.0), 2.0) = 2
              and then Drawing_At (Marks, 2, (25.0, 20.0), 2.0) = 0, "the topmost drawing on the page");
      Lines := Wrap ("one two three" & ASCII.LF & "fourfivesix", 7);
      Assert (Lines.Last_Index = 4 and then Lines (1) = "one two" and then Lines (2) = "three"
              and then Lines (3) = "fourfiv" and then Lines (4) = "esix",
              "wrapped at spaces, line ends and long words");
      Lines := Wrap (Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode ("Ærø ø"), 3);
      Assert (Lines.Last_Index = 2 and then Lines (1) = Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode ("Ærø"),
              "UTF-8 counts characters");
   end Check_Adjusting;

begin
   Check_Measure;
   Check_Drawings;
   Check_Adjusting;
   Check_Polygon;
   Check_Magnifier;
   Check_Speech;
   Check_Snapshot;
   Check_Ink;
   Check_Transforms;

   Check_Index;

   Check_Rendering;

   Check_Cache;
   Check_Slider;
end Layout_Checks;
