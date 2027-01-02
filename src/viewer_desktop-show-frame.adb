separate (Viewer_Desktop.Show)
function Frame return GPU.Submission_Batch is
   Background : Rectangle_Command_Vectors.Vector;
   Images : Image_Quad_Vectors.Vector;
   Labels : Text_Command_Vectors.Vector;
   --  The toolbar's icons.
   Shapes : Triangle_Command_Vectors.Vector;
   --  What lies over the whole frame, as Files draws its settings pane: the backdrop and the pane, with its text.
   Front : Rectangle_Command_Vectors.Vector;
   Front_Labels : Text_Command_Vectors.Vector;
   --  The overlay's icons, from guikit's icon atlas: the file chooser's.
   Front_Icons : Icon_Command_Vectors.Vector;
   --  @enum Main The focused tab: controls, its page and dialogs.
   --  @enum Other The other pane of a split view: only its pages.
   --  @enum Finish What covers both panes, then accessibility and mirroring.
   type Stage is (Main, Other, Finish);
   --  Draw one tab into its pane.
   --  @param Index The tab.
   --  @param Step What to draw.
   --  @param Right_Pane The tab is in the right pane of a split view.
   procedure Draw (Index : Positive; Step : Stage; Right_Pane : Boolean) is separate;
begin
   --  The picture of a copy being placed is decoded while its new PDF's path is asked for, and dropped after.
   declare
      use type Viewer_Picture_Preview.State;
      Started : Boolean;
   begin
      if not Previewing_Picture then
         if Viewer_Picture_Preview.Poll /= Viewer_Picture_Preview.Idle then
            Viewer_Picture_Preview.Forget;
         end if;
      elsif Viewer_Picture_Preview.Poll = Viewer_Picture_Preview.Idle then
         Viewer_Picture_Preview.Start (To_String (Pending_Other), Started);
      elsif Viewer_Picture_Preview.Poll = Viewer_Picture_Preview.Failed then
         Message := To_Unbounded_String (Text ("picture_unreadable"));
      end if;
   end;
   --  The signature decoder follows the chosen signature picture, so the marks placed with it show it.
   declare
      Started : Boolean;
   begin
      if Settings.Signature_Picture /= Signature_Decoded then
         Viewer_Signature_Picture.Forget;
         Signature_Decoded := Null_Unbounded_String;
      end if;
      if Length (Settings.Signature_Picture) > 0 and then Length (Signature_Decoded) = 0 then
         Viewer_Signature_Picture.Start (To_String (Settings.Signature_Picture), Started);
         if Started then
            Signature_Decoded := Settings.Signature_Picture;
         end if;
      end if;
   end;
   if Split and then (Tabs (Left_Tab).Id = 0 or else Tabs (Right_Tab).Id = 0 or else Left_Tab = Right_Tab
                      or else Current not in Left_Tab | Right_Tab)
   then
      Split := False;
   end if;
   Draw (Current, Main, Split and then Current = Right_Tab);
   if Split then
      Draw ((if Current = Left_Tab then Right_Tab else Left_Tab), Other, Current = Left_Tab);
   end if;
   Draw (Current, Finish, Split and then Current = Right_Tab);
   return GPU.Build_Submission
     (Background, Shapes, Front_Icons, Front,
      (Width => Width, Height => Height, Main_Width => Width, Main_Height => Height, others => <>),
      Settings.Theme, Guikit.Text.Build_Glyphs (Font, Labels, Front_Labels), Images);
end Frame;
