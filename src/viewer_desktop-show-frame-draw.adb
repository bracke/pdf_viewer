separate (Viewer_Desktop.Show.Frame)
procedure Draw (Index : Positive; Step : Stage; Right_Pane : Boolean) is
   Tab : View renames Tabs (Index);
   Reader : Reading renames Tab.Reader;
   Local_Boxes : VT.Regions.Vector;
   Tints : Viewer_Highlights.Colors (1 .. 8192);
   Tile_Count, Overlay_Count : Natural := 0;
   Info : constant Snapshot := Inspect (App, Tab.Id);
   Side : constant Natural := (if Sidebar_Shown then Side_Width else 0);
   Top : constant Natural := (if Focused then 0 else 76);
   --  The information pane takes the window's end, as in Files, and the document what is left.
   Pane_Room : constant Natural := Info_Room;
   Whole_Width : constant Positive := Integer'Max (1, Width - Side - Pane_Room);
   Half : constant Natural := Whole_Width / 2;
   CW : constant Positive :=
     (if not Split then Whole_Width elsif Right_Pane then Integer'Max (1, Whole_Width - Half - 1)
      else Integer'Max (1, Half - 1));
   CH : constant Positive := Integer'Max (1, Height - Top - (if Focused then 0 else 32));
   Whole_Left : constant Natural := (if RTL then Pane_Room else Side);
   Left_Edge : constant Natural := Whole_Left + (if Split and then Right_Pane then Half + 1 else 0);
   Clip : constant Image_Rectangle := (Left_Edge, Top, CW, CH);
   function Search_Places return Search_Boxes is
     (Search_Layout (Side + 22, Side + Whole_Width - 22, Text ("literal"), Text ("words"), Text ("invisible")));
   Incomplete : Boolean := False;
   procedure Rect (X, Y, DX, DY : Natural; Color : Render_Color) is
   begin
      Background.Append (Rectangle_Command'(X, Y, DX, DY, Color));
   end Rect;
   procedure Label (X, Y, DX : Natural; Value : String; Color : Render_Color := Text_Color) is
   begin
      if X >= Width or else Y >= Height then
         return;
      end if;
      Labels.Append (Text_Command'(X => X, Y => Y, Width => Natural'Min (DX, Width - X), Height => 22,
                                   Text => To_Unbounded_String (Clean (Value)),
                                   Color => Color, others => <>));
   end Label;
   Cursor : Natural := 6;
   Zoom_Label : Natural := 0;
   --  The pointer in frame pixels, mirrored as a click is, so it meets the controls where they were laid out.
   function Under_Pointer (X, Y, DX, DY : Natural) return Boolean is
      Pointer_X : constant Integer := Integer (Long_Float (Win.X) * Scale);
      Hover_X : constant Integer := (if RTL then Width - Pointer_X - 1 else Pointer_X);
      Hover_Y : constant Integer := Integer (Long_Float (Win.Y) * Scale);
   begin
      return Win.Inside and then Hover_X in X .. X + DX - 1 and then Hover_Y in Y .. Y + DY - 1;
   end Under_Pointer;
   --  The toolbar, drawn as Files draws its own: icon buttons in groups.
   procedure Toolbar is separate;

   function Describe_Page (Number : Positive; Page : out Pages.Page_Descriptor) return Boolean is
   begin
      for D of Known loop
         if D.Id = Tab.Id and then D.Document = Info.Version.Document and then D.Page.Index = Number then
            Page := D.Page;
            return True;
         end if;
      end loop;
      if not Tab.Failed then
         Describe (App, Tab.Id, Number, Status);
         Waiting := Status = Success;
      end if;
      return False;
   end Describe_Page;

   procedure Draw_Page (P : Placement; Number : Positive) is
      Left : constant Long_Long_Integer := Long_Long_Integer (P.Origin.X);
      Upper : constant Long_Long_Integer := Long_Long_Integer (P.Origin.Y);
      L : constant Long_Long_Integer := Long_Long_Integer'Max (0, Long_Long_Integer (Left_Edge) - Left);
      T : constant Long_Long_Integer := Long_Long_Integer'Max (0, Long_Long_Integer (Top) - Upper);
      R : constant Long_Long_Integer := Long_Long_Integer'Min (Long_Long_Integer (P.Width),
                                                               Long_Long_Integer (Left_Edge + CW) - Left);
      B : constant Long_Long_Integer := Long_Long_Integer'Min (Long_Long_Integer (P.Height),
                                                               Long_Long_Integer (Top + CH) - Upper);
      Capped : Boolean;
      Before : constant Natural := Images.Last_Index;
      --  Whether a row is a form field with a value entered in the tab.
      function Entered (Item : Viewer_Details.Row) return Boolean is
        (Viewer_Details."=" (Item.Category, Viewer_Details.Widget) and then Tab.Fills.Contains (Item.Field_Name));

      --  An entered value at its field's upper left: the text, the option shown, or X for a button that is on.
      procedure Fill_Label (Item : Viewer_Details.Row) is
         B : Pdflib.Geometry.Rectangle renames Item.Bounds;
         A : constant Pdflib.Geometry.Point := Viewer_Layout.Forward (P, (B.Lower_Left.X, B.Upper_Right.Y));
         Z : constant Pdflib.Geometry.Point := Viewer_Layout.Forward (P, (B.Upper_Right.X, B.Lower_Left.Y));
         Left : constant Long_Float := Long_Float'Min (A.X, Z.X);
         Upper : constant Long_Float := Long_Float'Min (A.Y, Z.Y);
         Value : constant String := Fill_Value (Tab, Item);
         Shown : constant String :=
           (case Item.Form_Kind is
               when Pdflib.Forms.Button => (if Value = "Off" then "" else "X"),
               when Pdflib.Forms.Choice => Display_Of (Item, Value),
               when others => Value);
      begin
         if Shown'Length > 0 and then Left in Long_Float (Clip.X) .. Long_Float (Clip.X + Clip.Width) - 1.0
           and then Upper in Long_Float (Clip.Y) .. Long_Float (Clip.Y + Clip.Height) - 1.0
         then
            Label (Natural (Left) + 2, Natural (Upper), Natural (abs (Z.X - A.X)), Shown);
         end if;
      end Fill_Label;

      --  Entered form values over their fields: an opaque patch, then the value.
      procedure Draw_Fills is
         Boxes : VT.Regions.Vector;
         Capped : Boolean;
      begin
         if Tab.Fills.Is_Empty or else Tab.Panel.Page /= Number or else Images.Last_Index = Before then
            return;
         end if;
         for Item of Tab.Panel.Entries loop
            if Entered (Item) then
               declare
                  B : Pdflib.Geometry.Rectangle renames Item.Bounds;
               begin
                  Boxes.Append (VT.Region'(Number, [(B.Lower_Left.X, B.Lower_Left.Y),
                                                    (B.Upper_Right.X, B.Lower_Left.Y),
                                                    (B.Upper_Right.X, B.Upper_Right.Y),
                                                    (B.Lower_Left.X, B.Upper_Right.Y)]));
               end;
            end if;
         end loop;
         if not Boxes.Is_Empty then
            Viewer_Highlights.Draw (Boxes, Number, P, Clip, Images, Capped, 20 - Overlay_Count, Opaque => True);
            Overlay_Count := Overlay_Count + 1;
            for Item of Tab.Panel.Entries loop
               if Entered (Item) then
                  Fill_Label (Item);
               end if;
            end loop;
         end if;
      end Draw_Fills;

      --  A text box's text at its box's upper left.
      procedure Box_Label (M : Local.Mark) is
         A : constant Pdflib.Geometry.Point := Viewer_Layout.Forward (P, M.Strokes (1) (1));
         Z : constant Pdflib.Geometry.Point := Viewer_Layout.Forward (P, M.Strokes (1) (2));
         Left : constant Long_Float := Long_Float'Min (A.X, Z.X);
         Upper : constant Long_Float := Long_Float'Min (A.Y, Z.Y);
         Wide : constant Natural := Natural (abs (Z.X - A.X));
         --  Labels are about 11 framebuffer pixels a character and 22 a line.
         Lines : constant Viewer_Drawings.Line_Lists.Vector :=
           Viewer_Drawings.Wrap (To_String (M.Body_Text), Integer'Max (1, (Wide - 8) / 11));
         Room : constant Positive := Integer'Max (1, Natural (abs (Z.Y - A.Y)) / 22);
      begin
         if Length (M.Body_Text) > 0 and then Left in Long_Float (Clip.X) .. Long_Float (Clip.X + Clip.Width) - 1.0
           and then Upper in Long_Float (Clip.Y) .. Long_Float (Clip.Y + Clip.Height) - 1.0
         then
            for I in 1 .. Natural'Min (Lines.Last_Index, Room) loop
               Label (Natural (Left) + 4, Natural (Upper) + 2 + 22 * (I - 1), Integer'Max (1, Wide - 4), Lines (I));
            end loop;
         end if;
      end Box_Label;

      --  Drawings on this page as bars along their lines, the one being drawn
      --  last; a drawing being adjusted shows where it goes and its corners.
      procedure Draw_Drawings is
         Boxes : VT.Regions.Vector;
         Colors : Viewer_Highlights.Colors (1 .. 4096);
         Mine : constant Boolean := Index = Current;
         --  Framebuffer pixels in a point at this zoom.
         Per_Point : constant Long_Float :=
           Viewer_Measure.Distance (Viewer_Layout.Forward (P, (0.0, 0.0)), Viewer_Layout.Forward (P, (1.0, 0.0)));
         procedure Add
           (Kind : Local.Drawing_Kind; Strokes : Local.Stroke_Lists.Vector; Color : Viewer_Highlights.Ink;
            Width : Positive)
         is
            First : constant Positive := Boxes.Last_Index + 1;
         begin
            Viewer_Drawings.Outline
              (Kind, Strokes, Number, P, Long_Float'Max (1.0, Long_Float (Width) * Per_Point / 2.0), Boxes,
               Colors'Last - Boxes.Last_Index, Long_Float (Width));
            Colors (First .. Boxes.Last_Index) := [others => Color];
         end Add;
         --  The I-th mark as it is shown: moved while it is dragged.
         function Shown (I : Positive) return Local.Mark is
           (if Mine and then Pen.Adjusting and then Pen.Chosen = I and then Pen.Page = Number then Pen.Moved
            else States (Tab.Slot).Data.Entries (I));
         --  Small squares at the corners and the middles of the sides of the drawing being adjusted.
         procedure Add_Handles (M : Local.Mark) is
            type Corners is array (1 .. 8) of Pdflib.Geometry.Point;
            Box : constant Pdflib.Geometry.Rectangle := Viewer_Drawings.Extent (M);
            --  Half a handle's side, in canonical units.
            Half : constant Long_Float := 4.0 / Long_Float'Max (0.01, Per_Point);
            Middle : constant Pdflib.Geometry.Point :=
              ((Box.Lower_Left.X + Box.Upper_Right.X) / 2.0, (Box.Lower_Left.Y + Box.Upper_Right.Y) / 2.0);
         begin
            for C of Corners'[Box.Lower_Left, (Box.Upper_Right.X, Box.Lower_Left.Y), Box.Upper_Right,
                              (Box.Lower_Left.X, Box.Upper_Right.Y), (Box.Lower_Left.X, Middle.Y),
                              (Middle.X, Box.Lower_Left.Y), (Box.Upper_Right.X, Middle.Y),
                              (Middle.X, Box.Upper_Right.Y)]
            loop
               if Boxes.Last_Index < Colors'Last then
                  Boxes.Append (VT.Region'(Number, Viewer_Measure.Bar (P, (C.X - Half, C.Y), (C.X + Half, C.Y), 4.0)));
                  Colors (Boxes.Last_Index) := 5;
               end if;
            end loop;
         end Add_Handles;
         function Entries return Natural is (if Has_State then States (Tab.Slot).Data.Entries.Last_Index else 0);
         --  A red cross over an annotation of this page that copies leave out.
         --  An outline of Box in palette slot Color.
         procedure Add_Frame (Box : Pdflib.Geometry.Rectangle; Color : Natural) is
            Corners : Local.Point_Lists.Vector;
         begin
            Corners.Append (Box.Lower_Left);
            Corners.Append (Box.Upper_Right);
            Add (Local.Rectangle, Local.Stroke_Lists.To_Vector (Corners, 1), Color, 2);
         end Add_Frame;
         --  A removed or moved annotation is crossed out where the page still draws it; a moved one is
         --  outlined where copies put it and a recoloured one in its new colour.
         procedure Add_Removed (C : Local.Annotation_Change) is
            B : Pdflib.Geometry.Rectangle renames C.Bounds;
            One, Two : Local.Point_Lists.Vector;
         begin
            if C.Page = Number and then not C.Removed and then C.Moved then
               Add_Frame (C.Frame, (if C.Recoloured then C.Color else 4));
            elsif C.Page = Number and then not C.Removed and then C.Recoloured then
               Add_Frame (B, C.Color);
            end if;
            if (C.Removed or else C.Moved) and then C.Page = Number and then B.Upper_Right.X - B.Lower_Left.X >= 1.0
              and then B.Upper_Right.Y - B.Lower_Left.Y >= 1.0
            then
               One.Append (B.Lower_Left);
               One.Append (B.Upper_Right);
               Two.Append (Pdflib.Geometry.Point'(B.Lower_Left.X, B.Upper_Right.Y));
               Two.Append (Pdflib.Geometry.Point'(B.Upper_Right.X, B.Lower_Left.Y));
               Add (Local.Line, Local.Stroke_Lists.To_Vector (One, 1), 4, 2);
               Add (Local.Line, Local.Stroke_Lists.To_Vector (Two, 1), 4, 2);
            end if;
         end Add_Removed;
         --  The frame of the document's own annotation being dragged on this page, with its handles.
         procedure Add_Held is
         begin
            if Mine and then Pen.Adjusting and then Pen.Existing > 0 and then Pen.Page = Number then
               Add (Local.Rectangle, Pen.Moved.Strokes, 5, 1);
               Add_Handles (Pen.Moved);
            end if;
         end Add_Held;
         --  A signature picture filling its mark's box, faded as the copy fades it, when the signature decoder
         --  holds that mark's picture; otherwise the box is outlined.
         function Add_Picture (M : Local.Mark) return Boolean is
            Pixels : Guikit.Shared_Bytes.Bytes;
            Wide, High : Natural;
            A : constant Pdflib.Geometry.Point := Viewer_Layout.Forward (P, M.Strokes (1) (1));
            B : constant Pdflib.Geometry.Point := Viewer_Layout.Forward (P, M.Strokes (1) (2));
         begin
            if M.Body_Text /= Signature_Decoded
              or else Viewer_Signature_Picture."/=" (Viewer_Signature_Picture.Poll, Viewer_Signature_Picture.Ready)
            then
               return False;
            end if;
            Viewer_Signature_Picture.Take (Pixels, Wide, High, M.Opacity);
            if Wide = 0 or else High = 0 then
               return False;
            end if;
            Images.Append (Guikit.Draw.Image_Quad'
                             (Pixels, Wide, High,
                              (Integer (Long_Float'Min (A.X, B.X)), Integer (Long_Float'Min (A.Y, B.Y)),
                               Natural'Max (1, Natural (abs (B.X - A.X))), Natural'Max (1, Natural (abs (B.Y - A.Y)))),
                              Clip));
            return True;
         end Add_Picture;
         --  The I-th mark's bars when it is a drawing on this page, with handles while it is adjusted.
         procedure Add_Mark (I : Positive) is
            M : constant Local.Mark := Shown (I);
         begin
            if M.Kind = Local.Picture and then M.Page = Number and then Add_Picture (M)
              and then not (Mine and then Pen.Adjusting and then Pen.Chosen = I)
            then
               null;
            elsif M.Kind in Local.Drawing_Kind and then M.Page = Number then
               Add (M.Kind, M.Strokes, M.Color, M.Width);
               if Mine and then Pen.Adjusting and then Pen.Chosen = I then
                  Add_Handles (M);
               end if;
            end if;
         end Add_Mark;
      begin
         if Images.Last_Index = Before then
            return;
         end if;
         for I in 1 .. Entries loop
            Add_Mark (I);
         end loop;
         if Has_State then
            for C of States (Tab.Slot).Data.Changes loop
               Add_Removed (C);
            end loop;
         end if;
         Add_Held;
         if Mine and then not Pen.Adjusting and then Pen.Page = Number and then Pen.Points.Last_Index >= 2 then
            Add (Pen.Tool, Local.Stroke_Lists.To_Vector (Pen.Points, 1), Pen.Color, Viewer_Drawings.Line_Width (Pen));
         end if;
         if not Boxes.Is_Empty then
            declare
               Start : constant Natural := Images.Last_Index;
            begin
               Viewer_Highlights.Draw (Boxes, Number, P, Clip, Images, Capped, 20 - Overlay_Count,
                                       Colors (1 .. Boxes.Last_Index));
               Overlay_Count := Overlay_Count + Images.Last_Index - Start;
               if Capped then
                  Message := To_Unbounded_String (Text ("limit"));
               end if;
            end;
         end if;
         for I in 1 .. Entries loop
            if Shown (I).Kind in Local.Text_Box | Local.Stamp and then Shown (I).Page = Number then
               Box_Label (Shown (I));
            end if;
         end loop;
      end Draw_Drawings;

      --  The picture a copy is about to place, fitted into its box as the copy will fit it, while the new PDF's
      --  path is asked for. The box is canonical, so in a view turned further the picture is shown upright.
      procedure Draw_Picture is
         Pixels : Guikit.Shared_Bytes.Bytes;
         Wide, High : Natural;
      begin
         if Images.Last_Index = Before or else not Previewing_Picture
           or else not (Place_Every or else Number = Place_Page)
           or else Viewer_Picture_Preview."/=" (Viewer_Picture_Preview.Poll, Viewer_Picture_Preview.Ready)
         then
            return;
         end if;
         Viewer_Picture_Preview.Take (Pixels, Wide, High, Place_Opacity);
         if Wide = 0 or else High = 0 then
            return;
         end if;
         declare
            Box_Width : constant Long_Float := Geometry.Width (Place_Box);
            Box_Height : constant Long_Float := Geometry.Height (Place_Box);
            Fit : constant Long_Float :=
              Long_Float'Min (Box_Width / Long_Float (Wide), Box_Height / Long_Float (High));
            Drawn_Width : constant Long_Float := Fit * Long_Float (Wide);
            Drawn_Height : constant Long_Float := Fit * Long_Float (High);
            Low_X : constant Long_Float := Place_Box.Lower_Left.X + (Box_Width - Drawn_Width) / 2.0;
            Low_Y : constant Long_Float := Place_Box.Lower_Left.Y + (Box_Height - Drawn_Height) / 2.0;
            A : constant Geometry.Point := Viewer_Layout.Forward (P, (Low_X, Low_Y));
            B : constant Geometry.Point := Viewer_Layout.Forward (P, (Low_X + Drawn_Width, Low_Y + Drawn_Height));
         begin
            Images.Append (Guikit.Draw.Image_Quad'
                             (Pixels, Wide, High,
                              (Integer (Long_Float'Min (A.X, B.X)), Integer (Long_Float'Min (A.Y, B.Y)),
                               Natural'Max (1, Natural (abs (B.X - A.X))), Natural'Max (1, Natural (abs (B.Y - A.Y)))),
                              Clip));
         end;
      end Draw_Picture;

      procedure Draw_Overlays is
      begin
         Draw_Drawings;
         Draw_Fills;
         if Images.Last_Index > Before and then not Local_Boxes.Is_Empty then
            declare
               Start : constant Natural := Images.Last_Index;
            begin
               Viewer_Highlights.Draw (Local_Boxes, Number, P, Clip, Images, Capped, 20 - Overlay_Count,
                                       Tints (1 .. Local_Boxes.Last_Index));
               Overlay_Count := Overlay_Count + Images.Last_Index - Start;
               if Capped then
                  Message := To_Unbounded_String (Text ("limit"));
               end if;
            end;
         end if;
         if Images.Last_Index > Before and then not Reader.Selection.Boxes.Is_Empty then
            declare
               Start : constant Natural := Images.Last_Index;
            begin
               Viewer_Highlights.Draw (Reader.Selection.Boxes, Number, P, Clip, Images, Capped, 20 - Overlay_Count);
               Overlay_Count := Overlay_Count + Images.Last_Index - Start;
            end;
            if Capped then
               Message := To_Unbounded_String (Text ("limit"));
            end if;
         end if;
         Draw_Picture;
      end Draw_Overlays;

      --  Ask the workers for a missing tile. A full work budget frees up as
      --  running jobs finish, so it waits rather than reporting the limit.
      procedure Request_Missing (Request : Tile_Request) is
         Code : Pdflib.Status;
      begin
         Request_Tile (App, Tab.Id, Request, Code);
         if Code = Success or else (Code = Resource_Limit_Exceeded and then Pending (App) > 0) then
            Waiting := True;
         else
            Message := To_Unbounded_String (Text ("limit"));
         end if;
      end Request_Missing;

      --  Whether tiles at twice the pixels of a page at zoom Factor can be asked for.
      function Lens_Possible (Factor : Long_Float) return Boolean is
         Zoom_To, Density : Long_Float;
         Possible : Boolean;
      begin
         Viewer_Magnifier.Doubled (Factor, Scale, Zoom'Last, Viewer_Layout.Density'Last, Zoom_To, Density, Possible);
         return Possible;
      end Lens_Possible;

      --  Remember the page for a sharp magnifier lens, when its zoom or pixel density can be doubled.
      procedure Note_Lens_Page is
      begin
         if Win.Track and then Lens_Count < Lens_Pages'Length and then Lens_Possible (Tab.Factor) then
            Lens_Count := Lens_Count + 1;
            Lens_Pages (Lens_Count) := (Info.Version, Number, (Integer (Left), Integer (Upper), P.Width, P.Height),
                                        Tab.Factor, Tab.Turn);
         end if;
      end Note_Lens_Page;

   begin
      if R <= L or else B <= T then
         return;
      end if;
      Visible_Count := Visible_Count + 1;
      Visible (Visible_Count) := (Tab.Id, Number, P);
      for Row in Natural (T / 512) .. Natural ((B - 1) / 512) loop
         for Column in Natural (L / 512) .. Natural ((R - 1) / 512) loop
            declare
               Request : constant Tile_Request :=
                 (Page => Number, Column => Column, Row => Row, Factor => Tab.Factor, Scale => Scale,
                  Turn => Tab.Turn, Reduced => Tab.Sizing /= Free, others => <>);
               Code : Pdflib.Status;
            begin
               if Tile_Count >= (if Reader.Selection.Boxes.Is_Empty and then Local_Boxes.Is_Empty
                                 then 30 else 24)
               then
                  Message := To_Unbounded_String (Text ("limit"));
                  return;
               end if;
               Viewer_Images.Emit (Pictures, Info.Version, Request, Integer (Left + Long_Long_Integer (Column) * 512),
                                   Integer (Upper + Long_Long_Integer (Row) * 512), Clip, Images, Code);
               if Code in Success | Incomplete_Rendering then
                  Tile_Count := Tile_Count + 1;
               end if;
               Has_Page := Has_Page or else Code in Success | Incomplete_Rendering;
               if Code = Invalid_State and then not Tab.Failed then
                  Request_Missing (Request);
               elsif Code = Incomplete_Rendering then
                  Incomplete := True;
               end if;
            end;
         end loop;
      end loop;
      Note_Lens_Page;
      Draw_Overlays;
   end Draw_Page;

   --  A command's name, as its accessible name and its tooltip.
   function Caption (Op : Command) return String is
     (Text (case Op is
               when Menu => "commands", when Quit => "quit_app",
               when others => Ada.Characters.Handling.To_Lower (Op'Image)));
   --  The thumbnail at position Place, page I, centred in the W pixels from X at Y and clipped to the Clip_W pixels
   --  from Clip_X: as held, at whatever size, while one Edge pixels wide is asked for; or a word for why not.
   procedure Thumb_Cell (Place, I : Positive; X, Y, W, Clip_X, Clip_W : Natural; Edge : Positive) is separate;
   --  The page overview, filling the page area: a grid of the pages' thumbnails in their order.
   procedure Overview_Grid is separate;
   procedure Publish is separate;
   procedure Draw_Sidebar is separate;
   procedure Draw_Info is separate;
   procedure Draw_Dialog is separate;
   --  The settings panel, as guikit draws it for Files.
   procedure Settings_Rows is separate;
   procedure Canvas is
      Facing : constant Boolean := Tab.Layout in Spread | Continuous_Spread;
      Scrolling : constant Boolean := Tab.Layout in Continuous | Continuous_Spread;

      --  First page of the row after the one starting at Start.
      function Next_Row (Start : Positive) return Positive is
        (Start + (if Facing and then Paired (Start) then 2 else 1));

      --  Whether the row starting at Start shows two pages.
      function Pair_At (Start : Positive) return Boolean is
        (Facing and then Paired (Start) and then Start < Info.Pages);

      procedure Lay_Out is
         Page, Second : Pages.Page_Descriptor;
         P, Q : Placement;
         Pair : constant Boolean := Pair_At (Tab.Page);
         Span : constant Positive :=
           Integer'Max (1, (CW - 32) / (if Pair or else Tab.Layout = Continuous_Spread then 2 else 1));
         Row_Height : Natural := 0;
         X, Y : Long_Float;
         function Fitted (Value : Pages.Page_Descriptor) return Zoom is
           (Fit (Value, Tab.Turn, Integer'Max (1, Integer (Long_Float (Span) / Scale)),
                 Integer'Max (1, Integer (Long_Float (CH - 24) / Scale)), Tab.Sizing = Across));

         --  Where a row of pages Total pixels wide starts: centred in the
         --  canvas for continuous facing pages, else as the first page.
         function Row_Left (Total : Natural) return Long_Float is
           (Long_Float (Left_Edge + 8 + Integer'Max
              (0, ((if Tab.Layout = Continuous_Spread then CW - 16 else Span) - Total) / 2)));

         --  Place the pages of the row starting at Start side by side, and
         --  draw them at Row_Y when Draw is set. Size is the row's height.
         --  False while one of its pages is not described yet.
         function Place_Row (Start : Positive; Row_Y : Long_Float; Draw : Boolean; Size : out Natural)
           return Boolean
         is
            Items : array (Start .. Natural'Min (Info.Pages, Next_Row (Start) - 1)) of Placement;
            D : Pages.Page_Descriptor;
            Total : Natural := 0;
            Left : Long_Float;
         begin
            Size := 0;
            for I in Items'Range loop
               if not Describe_Page (I, D) then
                  return False;
               end if;
               Place (D, Tab.Factor, Scale, Tab.Turn, Items (I), Status);
               if Status /= Success then
                  return False;
               end if;
               Total := Total + Items (I).Width + (if I > Start then 12 else 0);
               Size := Natural'Max (Size, Items (I).Height);
            end loop;
            if Draw then
               Left := Row_Left (Total) + Tab.X;
               for I in Items'Range loop
                  Items (I).Origin := (Left, Row_Y);
                  Draw_Page (Items (I), I);
                  Left := Left + Long_Float (Items (I).Width) + 12.0;
               end loop;
            end if;
            return True;
         end Place_Row;

         --  Scroll to the next or previous row once the current one leaves
         --  the canvas.
         function Page_Changed return Boolean is
            Previous : Positive;
            Size : Natural;
         begin
            if not Scrolling then
               return False;
            elsif Tab.Y < -Long_Float (Row_Height) - 12.0 and then Next_Row (Tab.Page) <= Info.Pages then
               Tab.Page := Next_Row (Tab.Page);
               Tab.Y := Tab.Y + Long_Float (Row_Height) + 12.0;
            elsif Tab.Y > 0.0 and then Tab.Page > 1 then
               Previous := (if Facing then Spread_Start (Tab.Page - 1) else Tab.Page - 1);
               if not Place_Row (Previous, 0.0, False, Size) then
                  return True;
               end if;
               Tab.Y := Tab.Y - Long_Float (Size) - 12.0;
               Tab.Page := Previous;
            else
               return False;
            end if;
            Move_View (App, Tab.Id);
            Waiting := True;
            return True;
         end Page_Changed;

         procedure Draw_Adjacent is
            Start : Positive := Next_Row (Tab.Page);
            Size : Natural;
         begin
            if Pair then
               Q.Origin := (P.Origin.X + Long_Float (P.Width) + 12.0, P.Origin.Y);
               Draw_Page (Q, Tab.Page + 1);
            end if;
            if Scrolling then
               Y := P.Origin.Y + Long_Float (Row_Height) + 12.0;
               for Ignored in 1 .. 40 loop
                  exit when Start > Info.Pages or else Y >= Long_Float (Top + CH)
                    or else not Place_Row (Start, Y, True, Size);
                  Y := Y + Long_Float (Size) + 12.0;
                  Start := Next_Row (Start);
               end loop;
            end if;
         end Draw_Adjacent;

         --  Size the current row to the canvas when fitting and place its
         --  pages. False when there is no room for them.
         function Fit_And_Place return Boolean is
         begin
            if Tab.Sizing /= Free then
               Tab.Factor := Fitted (Page);
               if Pair then
                  Tab.Factor := Zoom'Min (Tab.Factor, Fitted (Second));
               end if;
            end if;
            Place (Page, Tab.Factor, Scale, Tab.Turn, P, Status);
            if Status = Success and then Pair then
               Place (Second, Tab.Factor, Scale, Tab.Turn, Q, Status);
            end if;
            if Status /= Success then
               Message := To_Unbounded_String (Text ("limit"));
               return False;
            end if;
            Row_Height := Natural'Max (P.Height, (if Pair then Q.Height else 0));
            X := Row_Left (if Pair and then Tab.Layout = Continuous_Spread then P.Width + 12 + Q.Width else P.Width);
            Y := Long_Float (Top + 8 + (if Scrolling then 0 else Integer'Max (0, (CH - P.Height - 16) / 2)));
            return True;
         end Fit_And_Place;

      begin
         if not Describe_Page (Tab.Page, Page) or else (Pair and then not Describe_Page (Tab.Page + 1, Second))
           or else not Fit_And_Place
         then
            return;
         end if;
         if Tab.Pinned then
            Anchor (P, Tab.Anchor_Point, Tab.Target);
            Tab.X := P.Origin.X - X;
            Tab.Y := P.Origin.Y - Y;
            Tab.Pinned := False;
         end if;
         if Page_Changed then
            return;
         end if;
         Tab.X := Long_Float'Max (-Long_Float (P.Width) + 1.0, Long_Float'Min (Tab.X, Long_Float (CW - 1)));
         Tab.Y := Long_Float'Max (-Long_Float (Row_Height) - 12.0, Long_Float'Min (Tab.Y, Long_Float (CH - 1)));
         P.Origin := (X + Tab.X, Y + Tab.Y);
         Tab.Mapping := P;
         Draw_Page (P, Tab.Page);
         Draw_Adjacent;
      end Lay_Out;

   begin
      --  Continuous facing pages scroll by rows, which start where spreads do.
      if Tab.Layout = Continuous_Spread and then Tab.Page /= Spread_Start (Tab.Page) then
         Tab.Page := Spread_Start (Tab.Page);
         Move_View (App, Tab.Id);
      end if;
      Lay_Out;
   end Canvas;

   procedure Tab_Strip is separate;

   procedure Sidebar_Pane is
   begin
      if Side > 0 then
         Rect (0, Top, Side, CH, Pane_Color);
         if not (Searching or else Palette or else Entering)
           and then Dialog = Reading_Page and then Info.Pages > 0
         then
            Draw_Sidebar;
         end if;
      end if;
   end Sidebar_Pane;

   procedure Link_Confirmation is
   begin
      Label (Side + 22, 126, CW, Text ("external"));
      for I in 1 .. Address_Lines loop
         exit when 208 + 26 * I > Height;
         Label (22, 138 + 26 * I, Width,
                Slice (Address, (I - 1) * Columns + 1, Natural'Min (I * Columns, Length (Address))));
      end loop;
      Label (22, Integer'Max (0, Integer'Min (Height - 60, 176 + 26 * Address_Lines)), Width,
             Text (if Can_Launch then "confirm" else "blocked"));
   end Link_Confirmation;

   --  The search form, as Files' filter field: what is typed in guikit's search field, the options as chips beside it
   --  that light up while on, and their keys under it. It spans the document once, split or not.
   procedure Search_Form is
      Boxes : constant Search_Boxes := Search_Places;
      F : Box renames Boxes (0);
      S : constant Wide_Wide_String := Wide.To_Wide_Wide_String (Draft.Query);
      function Bytes (N : Natural) return Natural is
        (String'(UTF.Encode (S (S'First .. S'First + Natural'Min (N, S'Length) - 1)))'Length);
      procedure Chip (I : Positive; Key : String; On : Boolean) is
         C : Box renames Boxes (I);
         Over : constant Boolean := Under_Pointer (C.X, C.Y, C.Width, C.Height);
      begin
         Rect (C.X, C.Y, C.Width, C.Height,
               (if On then Selection_Color elsif Over and then Win.Pressed then Pressed_Color
                elsif Over then Hover_Color else Pane_Color));
         Rect (C.X, C.Y, C.Width, 1, Border_Color);
         Rect (C.X, C.Y + C.Height - 1, C.Width, 1, Border_Color);
         Rect (C.X, C.Y, 1, C.Height, Border_Color);
         Rect (C.X + C.Width - 1, C.Y, 1, C.Height, Border_Color);
         Label (C.X + 10, C.Y + 5, C.Width - 20, Text (Key), (if On then Text_Color else Muted_Text_Color));
      end Chip;
   begin
      if Split and then Right_Pane then
         return;
      end if;
      Guikit.Widgets.Draw_Search_Field
        (Background, Labels, Width, Height, F.X, F.Y, F.Width, F.Height,
         Text_X => F.X + 10, Text_Width => Integer'Max (0, F.Width - 20), Count_Width => 0,
         Content => UTF.Encode (S), Cursor => Bytes (Caret), Placeholder => Text ("find_text"), Count => "",
         Line_Height => 22, Focused => True, Hovered => Under_Pointer (F.X, F.Y, F.Width, F.Height),
         Selected_From => Bytes (Natural'Min (Caret, Origin)), Selected_To => Bytes (Natural'Max (Caret, Origin)));
      Chip (1, "literal", Draft.Literal);
      Chip (2, "words", Draft.Words);
      Chip (3, "invisible", Draft.Invisible);
      Label (F.X, F.Y + F.Height + 14, Boxes (3).X + Boxes (3).Width - F.X,
             "F2  " & Text ("literal") & "    F3  " & Text ("words") & "    F4  " & Text ("invisible"),
             Muted_Text_Color);
   end Search_Form;

   procedure Number_Form is
   begin
      Label (Side + 28, 124, CW, Text (if Zooming then "zoom_percent" else "go_to") & "  " & Display_Field (Field, CW));
      if Zooming then
         Label (Side + 28, 166, CW, Text ("zoom_hint"));
      end if;
   end Number_Form;

   --  The command palette, as Files shows its own: guikit's palette over the dimmed window.
   procedure Command_Menu is separate;

   --  The file chooser, a dialog over the document in which Files' list of a folder is drawn.
   procedure File_Chooser is separate;

   procedure Welcome is
   begin
      Label (24, 116, Width, Text ("welcome"));
      Count := Count + 1;
      Controls (Count) := (24, 196, 160, 36, Choose);
      Rect (24, 196, 160, 36, Selected_Item_Color);
      Label (36, 203, 140, Text ("open"));
      Label (24, 154, Width, Text (if Hostkit.Host.Current = Hostkit.Host.MacOS then "mac_open_hint" else "open_hint"),
             Muted_Text_Color);
      if not Settings.Recent.Is_Empty then
         Count := Count + 1;
         Controls (Count) := (194, 196, 190, 36, Recent_Files);
         Rect (194, 196, 190, 36, Input_Color);
         Label (206, 203, 166, Text ("recent_files"));
      end if;
   end Welcome;

   procedure Password_Form is
   begin
      Label (36, 124, Width, Text (if Info.Password = Incorrect then "incorrect" else "password"));
      Rect (32, 158, 520, 36, Input_Color);
      Label (40, 165, 500, Mask (Entry_Text) & "|");
      Label (36, 204, Width, Text ("submit_hint"));
   end Password_Form;

   procedure Open_Status is
   begin
      Label (Side + 24, 120, CW, Text
               (if Info.Busy then "loading" elsif Info.Changed then "changed"
                elsif Info.Bad_Encryption then "malformed"
                elsif Info.Result = Encrypted_Document then "unknown_handler"
                elsif Info.Result = IO_Error then "io_failure"
                elsif Info.Result = Cancelled then "cancelled"
                elsif Info.Result = Resource_Limit_Exceeded then "limit"
                elsif Info.Result = Unsupported_Feature then "unsupported" else "invalid_pdf"),
             (if Info.Busy then Text_Color else Error_Text_Color));
   end Open_Status;

   --  Show the measured points as a dot and then as a bar between them.
   procedure Measure_Marks is
   begin
      if Measuring and then Measure_Points > 0 and then Measure_Page = Tab.Page and then Tab.Mapping.Width > 0 then
         Local_Boxes.Append
           (VT.Region'(Page => Tab.Page,
             Box => Viewer_Measure.Bar
               (Tab.Mapping, Measure_From, (if Measure_Points = 2 then Measure_To else Measure_From), 2.0 * Scale)));
         Tints (Local_Boxes.Last_Index) := 3;
      end if;
   end Measure_Marks;

   --  Show the current page's crop box as a frame, and the first corner of one being marked.
   procedure Crop_Marks is separate;

   --  Tint the last comparison's changes near the current page: green where words were added,
   --  blue where they changed, a red bar where words were removed, and amber where the drawing differs.
   procedure Change_Marks is
      Most : constant := 2_000;
   begin
      for C of Tab.Changes loop
         for R of C.Boxes loop
            if abs (R.Page - Tab.Page) <= 3 and then Local_Boxes.Last_Index < Most then
               Local_Boxes.Append (R);
               Tints (Local_Boxes.Last_Index) :=
                 (case C.Kind is when Viewer_Compare.Added => 1, when Viewer_Compare.Changed => 2,
                                 when Viewer_Compare.Removed => 4, when Viewer_Compare.Drawn => 0);
            end if;
         end loop;
      end loop;
   end Change_Marks;

   --  The playing video's latest frame in its annotation's place on the shown page, kept in
   --  proportion; centred on the canvas when the annotation has no place.
   procedure Media_Frame is separate;
   --  The reflow view: the page's text wrapped to the pane in a column of at most 72 characters, its titles and
   --  headings set apart by colour and a blank row, its tables a row of cells to a line, scrolled by
   --  Tab.Reflow_Top.
   procedure Reflow_Text is separate;

   procedure Page_Content is
   begin
      Measure_Marks;
      Crop_Marks;
      Change_Marks;
      if Has_State then
         for M of States (Tab.Slot).Data.Entries loop
            Tints (Local_Boxes.Last_Index + 1 .. Local_Boxes.Last_Index + M.Boxes.Last_Index) := [others => M.Color];
            Local_Boxes.Append (M.Boxes);
         end loop;
      end if;
      if Tab.Reflowing then
         Reflow_Text;
      else
         Canvas;
         Media_Frame;
      end if;
      if Can_Edit and then Tab.Restored and then Has_Page and then not Waiting and then not Tab.Pinned then
         declare
            S : Record_State renames States (Tab.Slot);
            P : constant Local.Position := Position_Of (Tab);
         begin
            if S.Data.Place /= P then
               if not Dirty (S) or else S.Due > Clock then
                  S.Due := Clock + Seconds (1);
               end if;
               S.Data.Place := P;
               S.Data.Revision := S.Data.Revision + 1;
            end if;
         end;
      end if;
   end Page_Content;

   procedure Document_Content is
   begin
      if Tab.Id = 0 then
         Welcome;
      elsif Info.Password /= None then
         Password_Form;
      elsif Info.Busy or else Info.Pages = 0 or else Tab.Failed then
         Open_Status;
      else
         Page_Content;
      end if;
   end Document_Content;

   --  The settings panel or the page overview, which take the page area as Files' panes take their window.
   procedure Pane_Rows is
   begin
      if Dialog = Page_Grid then
         Overview_Grid;
      else
         Settings_Rows;
      end if;
   end Pane_Rows;

   procedure Content is
   begin
      if Dialog in Settings_Pane | Page_Grid then
         Pane_Rows;
      elsif Dialog /= Reading_Page then
         Draw_Dialog;
      elsif Length (Address) > 0 then
         Link_Confirmation;
      elsif Searching then
         Search_Form;
      elsif Entering then
         Number_Form;
      else
         Document_Content;
      end if;
      if Pane_Room > 0 then
         Draw_Info;
      end if;
      if Choosing then
         File_Chooser;
      elsif Palette then
         Command_Menu;
      end if;
   end Content;

   --  What the bottom bar's fields do not show: the page's label, and what is unusual about the page or the
   --  document.
   function Page_Status return String is
     ((if Tab.Panel.Page = Tab.Page then To_String (Tab.Panel.Label) & "   " else "")
       & (if Incomplete then Text ("incomplete") elsif Waiting then Text ("loading") else "")
       & (if Info.Inconsistent then "   " & Text ("restricted") else "")
       & (if Tab.Warnings (Diagnostics.Font_Substituted) then "   " & Text ("substitute") else "")
       & (if Info.Repaired then "   " & Text ("repaired") else "")
       & (if Info.Security.Encrypted and then not Allowed (App, Tab.Id, Copy_Text)
          then "   " & Text ("no_copy") else ""));

   --  The bottom bar's status text: a message, the search, or the page's status.
   function Status_Text return String is
     ((if Length (Message) > 0 then To_String (Message)
              elsif Info.Pages = 0 then Text ("quit")
              elsif Has_State and then Dirty (States (Tab.Slot)) and then not Writer_Busy then
                Text ("page") & Tab.Page'Image & "   " & Text ("unsaved")
              elsif Reader.Scanning then Text ("searching") & Reader.Query.First.Page'Image & " /" & Info.Pages'Image
              elsif Reader.Chosen in 1 .. Reader.Hits.Last_Index then
                To_String (Reader.Notice) & "  " & Reader.Chosen'Image & " /" & Reader.Hits.Last_Index'Image
                & "   " & Text ("page") & Tab.Page'Image & "    "
                & To_String (Reader.Hits (Reader.Chosen).Snippet)
              elsif Length (Reader.Notice) > 0 then To_String (Reader.Notice)
              else Page_Status));
   --  The bottom bar as Files draws its own: the status text, then fields for the page, the document's size in
   --  kilobytes and pages, and the zoom, as a percentage and a slider.
   procedure Bottom_Bar is separate;
   --  The name of the toolbar button under the pointer, in a box below it, once the pointer has rested there.
   procedure Tooltip is separate;
   procedure Finish_Frame is
   begin
      if Zoom_Label > 0 then
         Labels (Zoom_Label).Text := To_Unbounded_String (Integer'Image (Integer (Tab.Factor * 100.0)) & "%");
      end if;
      if Bridge_Failed and then not Focused then
         Label (12, 72, Width, Text ("no_bridge"), Error_Text_Color);
      end if;
      if Attached or else Observe_Tree /= null then
         Publish;
      end if;
      Tooltip;
      if RTL then
         Guikit.Mirroring.Mirror (Background, Width);
         Guikit.Mirroring.Mirror (Shapes, Width);
         Guikit.Mirroring.Mirror (Labels, Width);
         Guikit.Mirroring.Mirror (Front, Width);
         Guikit.Mirroring.Mirror (Front_Labels, Width);
         Guikit.Mirroring.Mirror (Front_Icons, Width);
      end if;
   end Finish_Frame;
   --  The pages of the other pane, leaving the focused tab's page state alone.
   procedure Other_Pane is
      Saved_Page : constant Boolean := Has_Page;
      Saved_Wait : constant Boolean := Waiting;
   begin
      if Tab.Id /= 0 and then Info.Password = None and then Info.Pages > 0 and then not Info.Busy
        and then not Tab.Failed
      then
         Canvas;
      elsif Tab.Id /= 0 then
         Label (Left_Edge + 24, 120, CW, Text (if Info.Busy then "loading" else "blocked"), Muted_Text_Color);
      end if;
      Has_Page := Saved_Page;
      Waiting := Saved_Wait;
   end Other_Pane;

   --  A tile at twice the page's pixels: twice its zoom, or past the zoom's limit twice the pixel density, which
   --  renders the same pixels.
   procedure Lens_Tile (Item : Lens_Page; Column, Row : Natural; X, Y : Integer; Inner : Image_Rectangle) is
      Zoom_To, Density : Long_Float;
      Possible : Boolean;
      Code : Pdflib.Status;
   begin
      Viewer_Magnifier.Doubled (Item.Factor, Scale, Zoom'Last, Viewer_Layout.Density'Last, Zoom_To, Density, Possible);
      declare
         Request : constant Tile_Request :=
           (Page => Item.Page, Column => Column, Row => Row, Factor => Zoom_To, Scale => Density, Turn => Item.Turn,
            others => <>);
      begin
         Viewer_Images.Emit (Pictures, Item.Version, Request, X, Y, Inner, Images, Code);
         if Code = Invalid_State then
            Request_Tile (App, Item.Version.Id, Request, Code, Background => True);
         end if;
      end;
   end Lens_Tile;

   --  The lens: the frame's page images stretched at once, covered by up to four tiles rendered at
   --  twice the zoom, which are asked for in the background when missing.
   procedure Draw_Lens (Whole : Image_Rectangle) is
      X : constant Integer := Integer (Long_Float (Win.X) * Scale);
      Y : constant Integer := Integer (Long_Float (Win.Y) * Scale);
      Size : constant Positive := Positive (240.0 * Scale);
      Inner : constant Image_Rectangle := Viewer_Magnifier.Lens (X, Y, Size, Whole);
      Sharp : Natural := 0;
   begin
      Viewer_Magnifier.Draw (Images, 1, X, Y, Size, Whole, Natural (2.0 * Scale));
      for I in 1 .. Lens_Count loop
         declare
            Item : Lens_Page renames Lens_Pages (I);
            Cells : constant Viewer_Magnifier.Cell_Range :=
              Viewer_Magnifier.Cells (Inner, X, Y, Item.Shown, Viewer_Limits.Tile_Edge);
         begin
            if Cells.Found then
               for Row in Cells.First_Row .. Cells.Last_Row loop
                  for Column in Cells.First_Column .. Cells.Last_Column loop
                     exit when Sharp = 4;
                     Sharp := Sharp + 1;
                     Lens_Tile (Item, Column, Row, Cells.Origin_X + Column * Viewer_Limits.Tile_Edge,
                                Cells.Origin_Y + Row * Viewer_Limits.Tile_Edge, Inner);
                  end loop;
               end loop;
            end if;
         end;
      end loop;
   end Draw_Lens;

   --  The lens, a region to copy and the divider cover both panes.
   procedure Both_Panes is
      Whole : constant Image_Rectangle := (Whole_Left, Top, Whole_Width, CH);
   begin
      Split_Column := Whole_Left + Half;
      if Split then
         Rect (Whole_Left + Half - 1, Top, 2, CH, Selected_Item_Color);
      end if;
      if Snap_Points = 2 then
         Snap_Points := 0;
         Copy_Window := This;
         Viewer_Snapshots.Start (Viewer_Snapshots.Compose (Images, Snap_Region), Deliver => not Headless);
      end if;
      if Win.Track and then Has_Page then
         Draw_Lens (Whole);
      end if;
      Lens_Count := 0;
   end Both_Panes;

   --  The focused tab with the controls around it.
   procedure Main_Pane is
   begin
      Visible_Count := 0;
      Has_Page := False;
      Waiting := False;
      Count := 0;
      Rect (0, 0, Width, Height, Canvas_Color);
      --  The settings window, as Files': the pane across the whole window, and nothing else.
      if Shells (This).Settings_Only then
         Settings_Rows;
         return;
      end if;
      if Info.Pages > 0 and then Tab.Panel.Page /= Tab.Page and then not Tab.Failed then
         Describe (App, Tab.Id, Tab.Page, Status, Details => True);
      end if;
      if Info.Pages > 0 and then Tab.Signed_Document /= Info.Version.Document and then not Tab.Failed then
         Verify (App, Tab.Id, Anchors, Status, Settings.System_Trust, Online => Settings.Auto_Revocation);
         if Status = Success then
            Tab.Signatures.Clear;
            Tab.Files.Clear;
            Tab.Signed_Document := Info.Version.Document;
         end if;
      end if;
      if not Focused then
         Toolbar;
         Tab_Strip;
         Sidebar_Pane;
      end if;
      Content;
      if not Focused then
         Bottom_Bar;
      end if;
   end Main_Pane;
begin
   case Step is
      when Main =>
         Main_Pane;
      when Other =>
         Other_Pane;
      when Finish =>
         Both_Panes;
         Finish_Frame;
   end case;
end Draw;
