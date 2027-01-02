with Ada.Strings.Fixed;
with Guikit.Utf8;
with Viewer_Highlights;
package body Viewer_Signature_Art is
   use Ada.Strings.Unbounded;

   --  Value with two decimals, as SVG writes numbers.
   function Num (Value : Long_Float) return String is
      Hundredths : constant Long_Long_Integer := Long_Long_Integer (Value * 100.0);
      Whole : constant String := Ada.Strings.Fixed.Trim (Long_Long_Integer'Image (abs Hundredths / 100),
                                                         Ada.Strings.Left);
      Part : constant String := Ada.Strings.Fixed.Trim (Long_Long_Integer'Image (abs Hundredths mod 100 + 100),
                                                        Ada.Strings.Left);
   begin
      return (if Hundredths < 0 then "-" else "") & Whole & "." & Part (Part'First + 1 .. Part'Last);
   end Num;

   --  Text with &, <, > and " written as XML references.
   function Escaped (Text : String) return String is
      Result : Unbounded_String;
   begin
      for C of Text loop
         case C is
            when '&' => Append (Result, "&amp;");
            when '<' => Append (Result, "&lt;");
            when '>' => Append (Result, "&gt;");
            when '"' => Append (Result, "&quot;");
            when others => Append (Result, C);
         end case;
      end loop;
      return To_String (Result);
   end Escaped;

   --  How many characters UTF-8 Text holds: its bytes that do not continue a character.
   function Characters (Text : String) return Natural is
      Count : Natural := 0;
   begin
      for C of Text loop
         if Character'Pos (C) not in 16#80# .. 16#BF# then
            Count := Count + 1;
         end if;
      end loop;
      return Count;
   end Characters;

   function Image (Value : Positive) return String is (Ada.Strings.Fixed.Trim (Value'Image, Ada.Strings.Left));

   function Typed (Name : String) return String is
      Count : constant Natural := Characters (Name);
      --  About half an em a character at 96 pixels, with room at both ends.
      Width : constant Positive := 80 + 52 * Natural'Max (1, Count);
   begin
      if Name'Length = 0 or else Count > Longest_Name or else not Guikit.Utf8.Is_Valid (Name)
        or else (for some C of Name => Character'Pos (C) < 32 or else Character'Pos (C) = 127)
      then
         return "";
      end if;
      return "<svg xmlns=""http://www.w3.org/2000/svg"" width=""" & Image (Width) & """ height=""160"" viewBox=""0 0 "
        & Image (Width) & " 160""><text x=""" & Image (Width / 2)
        & """ y=""112"" text-anchor=""middle"" font-size=""96"" font-style=""italic"" "
        & "font-family=""Z003, URW Chancery L, Zapf Chancery, Brush Script MT, Segoe Script, cursive, serif"" "
        & "fill=""#1a2a6c"">" & Escaped (Name) & "</text></svg>";
   end Typed;

   function Drawn (Inks : Viewer_State.Marks.Vector) return Drawing is
      Low_X, Low_Y : Long_Float := Long_Float'Last;
      High_X, High_Y : Long_Float := Long_Float'First;
      Widest : Long_Float := 0.0;
      Count : Natural := 0;
      Result : Drawing;
      Paths : Unbounded_String;
      --  Two hexadecimal digits of V.
      function Hex (V : Natural) return String is
         Digit : constant String := "0123456789abcdef";
      begin
         return Digit (V / 16 + 1) & Digit (V mod 16 + 1);
      end Hex;
   begin
      for M of Inks loop
         for S of M.Strokes loop
            for P of S loop
               Low_X := Long_Float'Min (Low_X, P.X);
               Low_Y := Long_Float'Min (Low_Y, P.Y);
               High_X := Long_Float'Max (High_X, P.X);
               High_Y := Long_Float'Max (High_Y, P.Y);
               Count := Count + 1;
            end loop;
         end loop;
         Widest := Long_Float'Max (Widest, Long_Float (M.Width));
      end loop;
      if Count = 0 or else Count > Most_Points then
         return Result;
      end if;
      Low_X := Low_X - Widest / 2.0 - 1.0;
      Low_Y := Low_Y - Widest / 2.0 - 1.0;
      High_X := High_X + Widest / 2.0 + 1.0;
      High_Y := High_Y + Widest / 2.0 + 1.0;
      Result.Box := ((Low_X, Low_Y), (High_X, High_Y));
      for M of Inks loop
         declare
            C : constant Viewer_Highlights.RGB := Viewer_Highlights.Palette (M.Color);
         begin
            for S of M.Strokes loop
               if not S.Is_Empty then
                  Append (Paths, "<path d=""M" & Num (S.First_Element.X - Low_X) & " "
                          & Num (High_Y - S.First_Element.Y));
                  for I in S.First_Index + 1 .. S.Last_Index loop
                     Append (Paths, " L" & Num (S (I).X - Low_X) & " " & Num (High_Y - S (I).Y));
                  end loop;
                  --  A stroke of one point is a dot.
                  if S.Last_Index = S.First_Index then
                     Append (Paths, " l0.01 0");
                  end if;
                  Append (Paths, """ stroke=""#" & Hex (C (1)) & Hex (C (2)) & Hex (C (3)) & """ stroke-width="""
                          & Num (Long_Float (M.Width)) & """/>");
               end if;
            end loop;
         end;
      end loop;
      Result.SVG := To_Unbounded_String
        ("<svg xmlns=""http://www.w3.org/2000/svg"" width=""" & Num (4.0 * (High_X - Low_X)) & """ height="""
         & Num (4.0 * (High_Y - Low_Y)) & """ viewBox=""0 0 " & Num (High_X - Low_X) & " " & Num (High_Y - Low_Y)
         & """><g fill=""none"" stroke-linecap=""round"" stroke-linejoin=""round"">" & To_String (Paths)
         & "</g></svg>");
      return Result;
   end Drawn;
end Viewer_Signature_Art;
