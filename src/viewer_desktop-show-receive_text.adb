separate (Viewer_Desktop.Show)
procedure Receive_Text (Version : Stamp; Value : VT.Reply) is
begin
   for T of Tabs.all loop
      if T.Id = Version.Id then
         declare
            R : Reading renames T.Reader;
            procedure Receive_Selection is
            begin
               R.Selection := Value;
               R.Selecting := False;
               R.Notice := Null_Unbounded_String;
               if Value.Code /= Success or else Value.Empty or else Value.Miss or else Value.Fixed or else Value.Partial
               then
                  R.Notice := To_Unbounded_String
                    (Text (if Value.Code = Resource_Limit_Exceeded then "limit"
                           elsif Value.Code /= Success then "text_failed"
                           elsif Value.Fixed then "fixed_text"
                           elsif Value.Empty or else Value.Miss then "no_text" else "partial_text"));
               end if;
               if R.Center and then not Value.Boxes.Is_Empty then
                  T.Anchor_Point := Value.Boxes.First_Element.Box (1);
                  T.Target := (Long_Float (Width) / 2.0, Long_Float (Height) / 2.0);
                  T.Pinned := True;
               end if;
               R.Center := False;
            end Receive_Selection;

            procedure Receive_Matches is
            begin
               R.In_Flight := False;
               if Value.Code not in Success | Incomplete_Text | Incomplete_Rendering | Truncated_Results then
                  R.Failed_Page := R.Query.First.Page;
                  R.Partial := True;
                  R.Scanning := False;
                  R.Notice := To_Unbounded_String (Text ("text_failed") & R.Failed_Page'Image);
                  return;
               end if;
               R.Partial := R.Partial or else Value.Partial;
               R.Hits.Append (Value.Results);
               if R.Chosen = 0 and then not R.Hits.Is_Empty then
                  R.Chosen := 1;
                  R.Reveal := True;
               end if;
               R.Query.Cursor := Value.Next;
               if Value.Next.Page = 0 then
                  R.Query.First.Page := R.Query.First.Page + 1;
               end if;
            end Receive_Matches;

         begin
            Win.Dirty := True;
            if Value.Kind = VT.Reflow then
               if T.Reflowing and then T.Reflow_Page = Value.First.Page then
                  T.Reflow := Value.Layout;
                  T.Reflow_Ready := True;
                  if Value.Code /= Success then
                     Message := To_Unbounded_String (Text ("text_failed"));
                  end if;
               end if;
            elsif Value.Kind = VT.Read_Aloud then
               if T.Page = Value.First.Page then
                  T.Spoken := (if Value.Code /= Success then To_Unbounded_String (Text ("text_failed"))
                               elsif Value.Empty then To_Unbounded_String (Text ("no_text"))
                               else Value.Content);
               end if;
            elsif Value.Kind = VT.Select_Range then
               Receive_Selection;
            elsif Value.Kind = VT.Find then
               Receive_Matches;
            end if;
         end;
         return;
      end if;
   end loop;
end Receive_Text;
