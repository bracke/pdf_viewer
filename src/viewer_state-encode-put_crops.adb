separate (Viewer_State.Encode)
procedure Put_Crops is
begin
   if not Value.Crops.Is_Empty then
      declare
         Crops : constant Node := D.New_Array;
      begin
         for C of Value.Crops loop
            declare
               Obj : constant Node := D.New_Object;
            begin
               Number (Obj, "first", C.First);
               Number (Obj, "last", C.Last);
               D.Set_Member (Obj, "left", D.New_Float (C.Box.Lower_Left.X));
               D.Set_Member (Obj, "bottom", D.New_Float (C.Box.Lower_Left.Y));
               D.Set_Member (Obj, "right", D.New_Float (C.Box.Upper_Right.X));
               D.Set_Member (Obj, "top", D.New_Float (C.Box.Upper_Right.Y));
               D.Append (Crops, Obj);
            end;
         end loop;
         D.Set_Member (Root, "crops", Crops);
      end;
   end if;
end Put_Crops;
