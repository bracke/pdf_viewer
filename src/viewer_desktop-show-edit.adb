separate (Viewer_Desktop.Show)
procedure Edit (Value : in out Wide.Unbounded_Wide_Wide_String; E : Event; Max : Positive;
                Numeric : Boolean := False)
is
   S : constant Wide_Wide_String := Wide.To_Wide_Wide_String (Value);
   L : Natural := Natural'Min (S'Length, Natural'Min (Caret, Origin));
   R : Natural := Natural'Min (S'Length, Natural'Max (Caret, Origin));
   procedure Move (To : Natural) is
   begin
      Caret := To;
      if not E.Shift then
         Origin := To;
      end if;
   end Move;
   procedure Insert (Input : Wide_Wide_String) is
   begin
      if Input'Length > Max - (S'Length - (R - L))
        or else (for some C of Input => C < ' ' or else Wide_Wide_Character'Pos (C) in 127 .. 159
                 or else (Numeric and then C not in '0' .. '9'))
      then
         Message := To_Unbounded_String (Text ("limit"));
         return;
      end if;
      declare
         New_Text : constant Wide_Wide_String := S (1 .. L) & Input & S (R + 1 .. S'Last);
      begin
         if not Searching and then String'(UTF.Encode (New_Text))'Length > Max then
            Message := To_Unbounded_String (Text ("limit"));
            return;
         end if;
         Value := Wide.To_Unbounded_Wide_Wide_String (New_Text);
         Caret := L + Input'Length;
         Origin := Caret;
         Message := Null_Unbounded_String;
      end;
   end Insert;
   procedure Clipboard is
   begin
      if E.Key = K.A then
         Origin := 0;
         Caret := S'Length;
      elsif E.Key in K.C | K.X then
         if R > L then
            if Headless then
               Private_Clipboard := To_Unbounded_String (UTF.Encode (S (L + 1 .. R)));
            else
               W.Clipboard.Set (Native, UTF.Encode (S (L + 1 .. R)));
            end if;
            if E.Key = K.X then
               Insert ("");
            end if;
         end if;
      elsif E.Key = K.V then
         declare
            Data : constant String := (if Headless then To_String (Private_Clipboard) else W.Clipboard.Get (Native));
         begin
            if Data'Length > 4 * Max then
               Message := To_Unbounded_String (Text ("limit"));
            elsif Data /= "" then
               Insert (UTF.Decode (Data));
            end if;
         exception
            when Ada.Strings.UTF_Encoding.Encoding_Error => Message := To_Unbounded_String (Text ("limit"));
         end;
      end if;
   end Clipboard;
   procedure Edit_Character is
   begin
      if E.Key = K.Home then
         Move (0);
      elsif E.Key = K.Key_End then
         Move (S'Length);
      elsif E.Key = K.Left then
         Move (if not E.Shift and then L /= R then L else Integer'Max (0, Caret - 1));
      elsif E.Key = K.Right then
         Move (if not E.Shift and then L /= R then R else Natural'Min (S'Length, Caret + 1));
      elsif E.Key in K.Backspace | K.Delete then
         if L = R then
            if E.Key = K.Backspace then
               L := Integer'Max (0, L - 1);
            else
               R := Natural'Min (S'Length, R + 1);
            end if;
         end if;
         Insert ("");
      elsif E.Char >= ' ' then
         Insert ([1 => E.Char]);
      end if;
   end Edit_Character;
begin
   Caret := Natural'Min (Caret, S'Length);
   Origin := Natural'Min (Origin, S'Length);
   if E.Primary and then E.Key in K.A | K.C | K.V | K.X then
      Clipboard;
   else
      Edit_Character;
   end if;
exception
   when Glfw.Operation_Exception => Message := To_Unbounded_String (Text ("clipboard_error"));
end Edit;
