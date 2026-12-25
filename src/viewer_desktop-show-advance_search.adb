separate (Viewer_Desktop.Show)
procedure Advance_Search is
   T : View renames Tabs (Current);
   R : Reading renames T.Reader;
   Info : constant Snapshot := Inspect (App, T.Id);
begin
   if R.Scanning and then not R.In_Flight then
      if R.Query.First.Page > Info.Pages then
         R.Scanning := False;
         R.Complete := not R.Partial;
         R.Notice := To_Unbounded_String
           (if R.Partial then Text ("partial_text") elsif R.Hits.Is_Empty then Text ("no_matches")
            else Text ("matches") & R.Hits.Last_Index'Image);
      elsif R.Hits.Last_Index >= 1_000 then
         R.Scanning := False;
         R.More := True;
         R.Notice := To_Unbounded_String (Text ("more_matches"));
      else
         R.Query.Maximum := Natural'Min (100, 1_000 - R.Hits.Last_Index);
         Request_Text (App, T.Id, R.Query, Status);
         R.In_Flight := Status = Success;
         if not R.In_Flight then
            R.Scanning := False;
            R.Notice := To_Unbounded_String (Text ("limit"));
         end if;
      end if;
   end if;
   if R.Reveal then
      R.Reveal := False;
      if Panel_Mode = Results then
         T.Row := R.Chosen;
      end if;
      declare
         M : constant Search.Match := R.Hits (R.Chosen).Span;
      begin
         Jump (M.Page);
         Select_Text ((Page => M.Page, Position => M.Text_First, others => <>),
                      (Page => M.Page, Position => M.Text_Last + 1, others => <>), True);
      end;
   end if;
end Advance_Search;
