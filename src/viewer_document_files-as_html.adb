separate (Viewer_Document_Files)
function As_HTML (Item : Document; Name : String) return String is
   Result : Unbounded_String;
   LF : constant Character := Character'Val (10);

   function Points (V : Long_Float) return String is (Image (Integer (Long_Float'Rounding (V))) & "pt");

   --  A family name for CSS: letters, digits and spaces only, quoted, then its kind's generic family.
   function Family_CSS (S : Run_Style) return String is
     ("'" & Family_Name (S) & "'," & (case S.Kind is when Sans => "sans-serif", when Serif => "serif",
                                                    when Mono => "monospace"));

   procedure Put_Runs (Part : Block) is
   begin
      for R in Part.First_Run .. Part.Last_Run loop
         declare
            Run : Text_Run renames Item.Runs (R);
            S : Run_Style renames Run.Style;
         begin
            Append (Result, "<span style=""font-family:" & Family_CSS (S) & ";font-size:"
                    & Image (Half_Points (S) / 2) & (if Half_Points (S) mod 2 = 1 then ".5" else "") & "pt"
                    & (if S.Bold then ";font-weight:bold" else "") & (if S.Italic then ";font-style:italic" else "")
                    & (if Is_Black (S) then "" else ";color:#" & Colour_Hex (S)) & """>" & Escaped (Run.Text)
                    & "</span>");
         end;
      end loop;
   end Put_Runs;

   procedure Open_Page (Columns : Positive) is
   begin
      Append (Result, (if Columns > 1 then "<section style=""column-count:" & Image (Columns)
                       & ";column-gap:24pt"">" else "<section>") & LF);
   end Open_Page;

   Page : Positive := 1;
   Table_Columns : Natural := 0;
begin
   Append (Result, "<!DOCTYPE html>" & LF & "<html>" & LF & "<head>" & LF & "<meta charset=""utf-8"">" & LF
           & "<title>" & Escaped_Bytes (Name) & "</title>" & LF
           & "<style>table{border-collapse:collapse;margin:6pt 0}td{border:1px solid #888;padding:2pt 4pt;"
           & "vertical-align:top}img{max-width:100%}</style>" & LF & "</head>" & LF & "<body>" & LF);
   Open_Page (if Item.Columns.Is_Empty then 1 else Item.Columns (1));
   for Part of Item.Blocks loop
      case Part.Kind is
         when Page_Break =>
            Page := Page + 1;
            Append (Result, "</section>" & LF & "<hr>" & LF);
            Open_Page (if Page <= Natural (Item.Columns.Length) then Item.Columns (Page) else 1);
         when Title | Heading | Paragraph =>
            declare
               Tag : constant String := (case Part.Kind is when Title => "h1", when Heading => "h2",
                                                           when others => "p");
            begin
               Append (Result, "<" & Tag & " dir=""auto"">");
               Put_Runs (Part);
               Append (Result, "</" & Tag & ">" & LF);
            end;
         when Table_Start =>
            Table_Columns := Part.Columns;
            Append (Result, "<table>" & LF);
         when Table_Cell =>
            if Part.Column = 1 then
               Append (Result, "<tr>");
            end if;
            Append (Result, "<td dir=""auto"">");
            Put_Runs (Part);
            Append (Result, "</td>" & (if Part.Column = Table_Columns then "</tr>" & LF else ""));
         when Table_End =>
            Append (Result, "</table>" & LF);
         when Picture =>
            declare
               P : Picture_Data renames Item.Pictures (Part.Image);
            begin
               Append (Result, "<p><img alt="""" style=""width:" & Points (P.Width) & ";height:" & Points (P.Height)
                       & """ src=""data:image/png;base64," & Base64 (To_String (P.PNG)) & """></p>" & LF);
            end;
      end case;
   end loop;
   Append (Result, "</section>" & LF & "</body>" & LF & "</html>" & LF);
   return To_String (Result);
end As_HTML;
