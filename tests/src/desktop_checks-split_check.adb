separate (Desktop_Checks)
procedure Split_Check is
   Inputs : Viewer_Chooser.Paths.Vector;
   Index, Stage, Plain : Natural := 0;
   procedure Inspect_Split
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 2_000, "bounded split" & Stage'Image);
      case Stage is
         when 0 =>
            Plain := Quads;
            Stage := 1;
            Send.Key := K.F10;
         when 1 =>
            if Quads > Plain then
               Stage := 2;
               Send.Key := K.Page_Down;
            end if;
         when 2 =>
            if Page = 2 then
               Stage := 3;
               Send := (Pointer => Viewer_Desktop.Down, X => 900, Y => 300, others => <>);
            end if;
         when 3 =>
            Assert (Page = 1, "the right pane keeps its own page" & Page'Image);
            Stage := 4;
            Send := (Pointer => Viewer_Desktop.Up, X => 900, Y => 300, others => <>);
         when 4 =>
            --  F6 moves to the other pane, as in Files: the left one, still on page 2, then back.
            Stage := 5;
            Send.Key := K.F6;
         when 5 =>
            Assert (Page = 2, "F6 goes to the left pane" & Page'Image);
            Stage := 6;
            Send.Key := K.F6;
         when 6 =>
            Assert (Page = 1, "F6 goes back to the right pane" & Page'Image);
            Stage := 7;
            Send.Key := K.F10;
         when others =>
            Assert (Page = 1 and then Quads <= Plain, "one pane again" & Quads'Image);
            Stage := 8;
            Send.Stop := True;
      end case;
   end Inspect_Split;
begin
   Inputs.Append (Root & "tests/fixtures/mixed.pdf");
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Split'Access) and then Stage = 8,
           "split view" & Stage'Image);
end Split_Check;
