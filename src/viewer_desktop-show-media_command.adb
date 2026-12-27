separate (Viewer_Desktop.Show)
procedure Media_Command (Op : Command) is
   T : View renames Tabs (Current);

   --  The first sound or video that can be played on the page, else in the document, else 0.
   function First_Playable return Natural is
   begin
      for Pass in 1 .. 2 loop
         for K in 1 .. T.Media.Last_Index loop
            if T.Media (K).Embedded and then (Pass = 2 or else T.Media (K).Page = T.Page) then
               return K;
            end if;
         end loop;
      end loop;
      return 0;
   end First_Playable;
begin
   case Op is
      when Play_Media =>
         if First_Playable = 0 then
            Message := To_Unbounded_String (Text ("media_none"));
         else
            Play_Clip (First_Playable);
         end if;
      when Pause_Media =>
         Viewer_Players.Toggle (Player);
      when Stop_Media =>
         Viewer_Players.Stop (Player);
         Play_Slot := 0;
         Message := To_Unbounded_String (Text ("media_stopped"));
      when others =>
         null;
   end case;
   Win.Dirty := True;
end Media_Command;
