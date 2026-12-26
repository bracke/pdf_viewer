separate (Viewer_Sessions)
procedure Type_Character (Item : in out Secret; Value : Wide_Wide_Character) is
begin
   if Wide_Wide_Character'Pos (Value) not in 32 .. 16#10FFFF#
     or else Wide_Wide_Character'Pos (Value) in 16#D800# .. 16#DFFF#
   then
      return;
   end if;
   declare
      Encoded : String := Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode ([1 => Value]);
   begin
      if Item.Used + Encoded'Length <= Item.Bytes'Length then
         Item.Bytes (Item.Used + 1 .. Item.Used + Encoded'Length) := Encoded;
         Item.Used := Item.Used + Encoded'Length;
         Item.Characters := Item.Characters + 1;
      end if;
      CryptoLib.Secure_Wipe.Wipe (Encoded'Address, Encoded'Length);
   end;
end Type_Character;
