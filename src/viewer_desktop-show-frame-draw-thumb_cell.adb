separate (Viewer_Desktop.Show.Frame.Draw)
procedure Thumb_Cell (Place, I : Positive; X, Y, W, Clip_X, Clip_W : Natural; Edge : Positive) is
   T : Thumb renames Thumbs (1 + Place mod Thumbs'Length);
   Held : constant Boolean :=
     T.Version.Id = Tab.Id and then T.Version.Document = Info.Version.Document and then T.Page = I;
   --  One already held at this edge, asked for, or found unavailable is not asked for again.
   Settled : constant Boolean := Held and then (T.Edge = Edge or else T.Want /= 0 or else T.Width = 0);
   Status : Pdflib.Status;
   --  A frame mirrored right to left turns its rectangles and labels round but not its images, which are
   --  placed mirrored here.
   function Across (Left, Span : Natural) return Natural is
     (if RTL then Natural'Max (0, Width - Left - Span) else Left);
   procedure Show_Held is
   begin
      if T.Width > 0 then
         Images.Append (Image_Quad'(T.Bytes, T.Width, T.Height,
                        (Across (X + (W - Natural'Min (W, T.Width)) / 2, T.Width), Y, T.Width, T.Height),
                        (Across (Clip_X, Clip_W), Top, Clip_W, CH)));
      else
         Label (X + 4, Y, Natural'Max (1, W - 4), Text (if T.Want = 0 then "incomplete" else "loading"));
      end if;
   end Show_Held;
   --  The slot remembers the edge asked for, keeping what it holds of the same page meanwhile.
   procedure Ask is
   begin
      Preview (App, Tab.Id, I, Edge, Status, Background => True);
      if Status = Success and then Held then
         T.Want := Edge;
      elsif Status = Success then
         T := (Version => Info.Version, Page => I, Want => Edge, others => <>);
      end if;
      if not Held then
         Label (X + 4, Y, Natural'Max (1, W - 4), Text (if Status = Success then "loading" else "limit"));
      end if;
   end Ask;
begin
   if Held then
      Show_Held;
   end if;
   if not Tab.Failed and then not Settled then
      Ask;
   end if;
end Thumb_Cell;
