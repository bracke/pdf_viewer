separate (Viewer_Desktop.Show)
procedure Change_Field (T : in out View; Item : Viewer_Details.Row) is
   use type Pdflib.Forms.Field_Kind;
begin
   Filling := Item;
   case Item.Form_Kind is
      when Pdflib.Forms.Button =>
         T.Fills.Include
           (Item.Field_Name,
            (if Fill_Value (T, Item) /= To_String (Item.On_State)
               or else (Item.Flags / Pdflib.Forms.No_Toggle_Flag) mod 2 = 1
             then Item.On_State else To_Unbounded_String ("Off")));
         Message := To_Unbounded_String (Text ("field_changed"));
      when Pdflib.Forms.Choice =>
         Mark_Index := 1;
         for I in 1 .. Choice_Count (Item) loop
            if Choice (Item, I, Export => True) = Fill_Value (T, Item) then
               Mark_Index := I;
            end if;
         end loop;
         Dialog := Fill_Choice;
      when others =>
         Field := Wide.To_Unbounded_Wide_Wide_String (UTF.Decode (Fill_Value (T, Item)));
         Caret := Wide.Length (Field);
         Origin := Caret;
         Dialog := Fill_Text;
   end case;
   Win.Dirty := True;
end Change_Field;
