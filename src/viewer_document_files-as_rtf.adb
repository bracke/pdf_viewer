separate (Viewer_Document_Files)
function As_RTF (Item : Document) return String is
   Result : Unbounded_String;
   LF : constant Character := Character'Val (10);

   --  The document's fonts and colours, in the order of RTF's tables.
   Fonts, Colours : Ada.Strings.Unbounded.Unbounded_String;
   Font_Count, Colour_Count : Natural := 0;

   package Name_Vectors is new Ada.Containers.Indefinite_Vectors (Positive, String);
   Font_Names, Colour_Names : Name_Vectors.Vector;

   function Font_Key (S : Run_Style) return String is (Family_Kind'Image (S.Kind) & ":" & Family_Name (S));

   function Font_Index (S : Run_Style) return Natural is
     (Natural (Font_Names.Find_Index (Font_Key (S))) - 1);

   function Colour_Index (S : Run_Style) return Natural is
     (if Is_Black (S) then 0 else Natural (Colour_Names.Find_Index (Colour_Hex (S))));

   procedure Collect is
   begin
      for Run of Item.Runs loop
         if not Font_Names.Contains (Font_Key (Run.Style)) then
            Font_Names.Append (Font_Key (Run.Style));
            Append (Fonts, "{\f" & Image (Font_Count) & (case Run.Style.Kind is when Sans => "\fswiss",
                                                         when Serif => "\froman", when Mono => "\fmodern")
                    & " " & Family_Name (Run.Style) & ";}");
            Font_Count := Font_Count + 1;
         end if;
         if not Is_Black (Run.Style) and then not Colour_Names.Contains (Colour_Hex (Run.Style)) then
            Colour_Names.Append (Colour_Hex (Run.Style));
            Append (Colours, "\red" & Image (Run.Style.Red) & "\green" & Image (Run.Style.Green) & "\blue"
                    & Image (Run.Style.Blue) & ";");
            Colour_Count := Colour_Count + 1;
         end if;
      end loop;
      if Font_Count = 0 then
         Font_Names.Append (Font_Key ((others => <>)));
         Append (Fonts, "{\f0\fswiss Arial;}");
      end if;
   end Collect;

   --  One UTF-16 unit as RTF's signed \u, with ? for readers without Unicode.
   procedure Unit (Code : Natural) is
   begin
      Append (Result, "\u" & Image (if Code >= 16#8000# then Code - 16#1_0000# else Code) & "?");
   end Unit;

   procedure Put_Text (Text : Wide_Wide_String) is
   begin
      for C of Text loop
         declare
            Code : constant Natural := Wide_Wide_Character'Pos (C);
         begin
            if C in '\' | '{' | '}' then
               Append (Result, "\" & Character'Val (Code));
            elsif Code in 16#20# .. 16#7E# then
               Append (Result, Character'Val (Code));
            elsif Code < 16#20# then
               null;
            elsif Code <= 16#FFFF# then
               Unit (Code);
            else
               Unit (16#D800# + (Code - 16#1_0000#) / 16#400#);
               Unit (16#DC00# + (Code - 16#1_0000#) mod 16#400#);
            end if;
         end;
      end loop;
   end Put_Text;

   procedure Put_Runs (Part : Block) is
   begin
      for R in Part.First_Run .. Part.Last_Run loop
         declare
            Run : Text_Run renames Item.Runs (R);
         begin
            Append (Result, "{\f" & Image (Font_Index (Run.Style)) & "\fs" & Image (Half_Points (Run.Style))
                    & (if Run.Style.Bold then "\b" else "") & (if Run.Style.Italic then "\i" else "")
                    & (if Colour_Index (Run.Style) > 0 then "\cf" & Image (Colour_Index (Run.Style)) else "")
                    & " ");
            Put_Text (Run.Text);
            Append (Result, "}");
         end;
      end loop;
   end Put_Runs;

   function Section (Columns : Positive) return String is
     ("\sectd" & (if Columns > 1 then "\cols" & Image (Columns) & "\colsx360" else "") & " ");

   --  The width of a table's columns: a page's text width shared out.
   Text_Width : constant := 9_360;
   Table_Columns : Positive := 1;
begin
   Collect;
   Append (Result, "{\rtf1\ansi\ansicpg1252\uc1\deff0{\fonttbl" & To_String (Fonts) & "}{\colortbl;"
           & To_String (Colours) & "}" & LF);
   Append (Result, Section (if Item.Columns.Is_Empty then 1 else Item.Columns (1)) & LF);
   for I in 1 .. Natural (Item.Blocks.Length) loop
      declare
         Part : constant Block := Item.Blocks (I);
      begin
         case Part.Kind is
            when Page_Break =>
               if Columns_Before (Item, I) = Columns_After (Item, I) then
                  Append (Result, "\page" & LF);
               else
                  Append (Result, "\sect" & Section (Columns_After (Item, I)) & "\sbkpage" & LF);
               end if;
            when Title | Heading | Paragraph =>
               Append (Result, "{\pard\plain" & (if Right_To_Left (Text_Of (Item, Part)) then "\rtlpar" else "")
                       & (if Part.Kind = Paragraph then "\sa120 " else "\sb120\sa120\keepn "));
               Put_Runs (Part);
               Append (Result, "\par}" & LF);
            when Table_Start =>
               Table_Columns := Positive'Max (1, Part.Columns);
            when Table_Cell =>
               if Part.Column = 1 then
                  Append (Result, "\trowd\trgaph108");
                  for C in 1 .. Table_Columns loop
                     Append (Result, "\clbrdrt\brdrs\clbrdrl\brdrs\clbrdrb\brdrs\clbrdrr\brdrs\cellx"
                             & Image (C * Text_Width / Table_Columns));
                  end loop;
                  Append (Result, LF);
               end if;
               Append (Result, "\pard\intbl ");
               Put_Runs (Part);
               Append (Result, "\cell" & (if Part.Column = Table_Columns then "\row" & LF else ""));
            when Table_End =>
               Append (Result, "\pard" & LF);
            when Picture =>
               declare
                  P : Picture_Data renames Item.Pictures (Part.Image);
                  Data : constant String := To_String (P.PNG);
               begin
                  Append (Result, "{\pard{\pict\pngblip\picw" & Image (P.Pixel_Width) & "\pich"
                          & Image (P.Pixel_Height) & "\picwgoal" & Image (Twips (P.Width)) & "\pichgoal"
                          & Image (Twips (P.Height)) & LF);
                  for K in Data'Range loop
                     Append (Result, Hex (Character'Pos (Data (K))));
                     if (K - Data'First) mod 64 = 63 then
                        Append (Result, LF);
                     end if;
                  end loop;
                  Append (Result, "}\par}" & LF);
               end;
         end case;
      end;
   end loop;
   Append (Result, "}" & LF);
   return To_String (Result);
end As_RTF;
