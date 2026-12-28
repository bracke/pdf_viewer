with Viewer_Page_Moves;
separate (State_Checks)
--  The marks of three pages rewritten as page 3, then page 1 turned a quarter: page 2's bookmark goes, page 3's
--  highlight and annotation change move to page 1 unchanged, and page 1's note and ink move to page 2 through
--  the turn, here x' = y, y' = 100 - x. A highlight whose every region was on page 2 goes too.
procedure Check_Page_Moves is
   use type Pdflib.Geometry.Point, Pdflib.Geometry.Rectangle;
   Turned : constant Pdflib.Geometry.Matrix := (A => 0.0, B => -1.0, C => 1.0, D => 0.0, E => 0.0, F => 100.0);
   Old_Out : constant Viewer_Page_Moves.Spaces (1 .. 3) := [others => Pdflib.Geometry.Identity];
   New_In : constant Viewer_Page_Moves.Spaces (1 .. 2) := [Pdflib.Geometry.Identity, Turned];
   Digest : constant Viewer_Sessions.Fingerprint := [others => 'a'];
   Before : Snapshot := (Pages => 3, others => <>);
   After : Snapshot;
   Pages : Pdflib.Page_Copies.Choice_Vectors.Vector;
   Trail : Point_Lists.Vector;
   Lit : Mark := (Kind => Highlight, Page => 3, Anchor => (10.0, 20.0), others => <>);
   Gone : Mark := (Kind => Highlight, Page => 2, Anchor => (1.0, 1.0), others => <>);
begin
   Pages.Append (Pdflib.Page_Copies.Page_Choice'(Source => 1, Page => 3, Turn => 0, others => <>));
   Pages.Append (Pdflib.Page_Copies.Page_Choice'(Source => 1, Page => 1, Turn => 1, others => <>));
   Before.Entries.Append (Mark'(Kind => Bookmark, Page => 2, others => <>));
   Lit.Boxes.Append (Viewer_Text.Region'(3, [(10.0, 20.0), (30.0, 20.0), (30.0, 25.0), (10.0, 25.0)]));
   Before.Entries.Append (Lit);
   Before.Entries.Append (Mark'(Kind => Note, Page => 1, Anchor => (10.0, 20.0), others => <>));
   Trail.Append (Pdflib.Geometry.Point'(40.0, 5.0));
   Before.Entries.Append (Mark'(Kind => Ink, Page => 1, Anchor => (40.0, 5.0),
                               Strokes => Stroke_Lists.To_Vector (Trail, 1), others => <>));
   Gone.Boxes.Append (Viewer_Text.Region'(2, [others => (1.0, 1.0)]));
   Before.Entries.Append (Gone);
   Before.Changes.Append (Annotation_Change'(Page => 3, Position => 1, Removed => True,
                                             Bounds => ((10.0, 10.0), (30.0, 20.0)), others => <>));
   Before.Changes.Append (Annotation_Change'(Page => 2, Position => 1, Removed => True, others => <>));
   Before.Changes.Append (Annotation_Change'(Page => 1, Position => 2, Moved => True,
                                             Frame => ((10.0, 20.0), (30.0, 40.0)), others => <>));
   Before.Fields.Append (Field_Value'(To_Unbounded_String ("name"), To_Unbounded_String ("value")));
   After := Viewer_Page_Moves.Moved (Before, Pages, Old_Out, New_In, Digest);
   Assert (After.Digest = Digest and then After.Pages = 2 and then Natural (After.Entries.Length) = 3,
           "page 2's bookmark and highlight go" & After.Entries.Length'Image);
   Assert (After.Entries (1).Kind = Highlight and then After.Entries (1).Page = 1
           and then After.Entries (1).Anchor = (10.0, 20.0) and then After.Entries (1).Boxes (1).Page = 1
           and then After.Entries (1).Boxes (1).Box (2) = (30.0, 20.0), "page 3's highlight on page 1");
   Assert (After.Entries (2).Kind = Note and then After.Entries (2).Page = 2
           and then After.Entries (2).Anchor = (20.0, 90.0), "page 1's note on page 2, turned");
   Assert (After.Entries (3).Page = 2 and then After.Entries (3).Strokes (1) (1) = (5.0, 60.0),
           "page 1's ink turned with its page");
   Assert (Natural (After.Changes.Length) = 2 and then After.Changes (1).Page = 1
           and then After.Changes (1).Bounds = ((10.0, 10.0), (30.0, 20.0))
           and then After.Changes (2).Page = 2 and then After.Changes (2).Frame = ((20.0, 70.0), (40.0, 90.0)),
           "annotation changes follow their pages");
   Assert (Natural (After.Fields.Length) = 1, "field values stay");
end Check_Page_Moves;
