separate (Viewer_Desktop.Show)
function Display_Field (Value : Wide.Unbounded_Wide_Wide_String; Pixels : Natural) return String is
   S : constant Wide_Wide_String := Wide.To_Wide_Wide_String (Value);
   L : constant Natural := Natural'Min (S'Length, Natural'Min (Caret, Origin));
   R : constant Natural := Natural'Min (S'Length, Natural'Max (Caret, Origin));
   Span : constant Positive := Integer'Max (1, (Pixels - 80) / 18);
   Left : constant Natural := Integer'Max (0, Integer'Min (Caret, S'Length) - Span);
   Start : constant Natural := Natural'Max (Left, L);
begin
   return UTF.Encode ((if Left > 0 then "..." else "") & S (Left + 1 .. Start)
                      & (if L = R then "|" else "[" & S (Start + 1 .. R) & "]") & S (R + 1 .. S'Last));
end Display_Field;
