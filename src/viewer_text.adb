with Pdflib.Security;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Pdflib.Annotations;
with Pdflib.Display_Lists;
with Pdflib.Pages;
with Pdflib.Selection;
package body Viewer_Text is
   package Wide renames Ada.Strings.Wide_Wide_Unbounded;
   use Pdflib;
   use Ada.Strings.Unbounded;
   package UTF renames Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
   procedure Run
     (Doc : Documents.Document; Item : Request; Disclose : Boolean;
      Cancel : Cancellation.Token_Access; Value : out Reply;
      Report : access procedure (Log : Diagnostics.Diagnostic_List) := null;
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices)
   is
      Sec : constant Security.Security_Info := Security.Info (Doc);
      function Permitted return Boolean is
         use type Diagnostics.Code;
         Opening : constant Diagnostics.Diagnostic_List := Doc.Open_Diagnostics;
      begin
         return Disclose
           and then (for all I in 1 .. Opening.Length =>
                       Opening.Element (I).Id /= Diagnostics.Permissions_Inconsistent)
           and then (not Sec.Encrypted or else Sec.Owner_Access
                     or else (if Item.Kind = Read_Aloud then Sec.Allowed.Extract_For_Accessibility
                              else Sec.Allowed.Copy));
      end Permitted;
      Reveal : constant Boolean := Permitted;
      Log : Diagnostics.Diagnostic_List;
      Code : Status renames Value.Code;
      A : constant Positive := Positive'Min (Item.First.Page, Item.Last.Page);
      B : constant Positive := Positive'Max (Item.First.Page, Item.Last.Page);

      procedure Record_Diagnostics is
      begin
         if Report /= null then
            Report (Log);
         end if;
      end Record_Diagnostics;
      procedure Scan is
         Found : Search.Search_Result;
         Page : constant Positive := Item.First.Page;
      begin
         if Wide.Length (Item.Query) not in 1 .. Search.Max_Query_Length then
            Code := Invalid_Argument;
            return;
         end if;
         Search.Find (Doc, Wide.To_Wide_Wide_String (Item.Query), Page, Page, Found, Log, Code,
                      (Case_Fold => not Item.Literal, Normalize_NFC => not Item.Literal,
                       Normalize_Whitespace => not Item.Literal, Whole_Word => Item.Words,
                       Include_Invisible => Item.Invisible, Max_Matches => Item.Maximum, others => <>),
                      Item.Cursor, Cancel);
         Record_Diagnostics;
         if Code not in Success | Truncated_Results | Incomplete_Text | Incomplete_Rendering then
            return;
         end if;
         Value.Partial := not Found.Is_Complete or else Code in Incomplete_Text | Incomplete_Rendering;
         if Found.Truncated then
            Value.Next := Found.Next;
         end if;
         for I in 1 .. Found.Match_Count loop
            declare
               M : Match := (Span => Found.Get (I), others => <>);
            begin
               if Reveal and then M.Span.Text_Last - M.Span.Text_First < 96 then
                  M.Snippet := To_Unbounded_String (UTF.Encode (Found.Matched_Text (I)));
               end if;
               Value.Results.Append (M);
            end;
         end loop;
      end Scan;

      procedure Extract (Page : Positive) is
         List : Display_Lists.Display_List;
         Data : Pdflib.Text.Extracted_Text;
         Items : Annotations.Annotation_List;
         Fixed : Boolean;
         L, R : Positive;
         procedure Resolve (C : in out Caret) is
         begin
            if C.Page /= Page then
               return;
            elsif C.Hit then
               if Fixed or else not Geometry.Is_Finite (C.Point.X) or else not Geometry.Is_Finite (C.Point.Y) then
                  Value.Miss := True;
                  return;
               end if;
               declare
                  H : constant Selection.Hit :=
                    Selection.Hit_Test (Data, C.Point, Long_Float'Max (0.0, Long_Float'Min (8.0, C.Distance)));
               begin
                  Value.Miss := Value.Miss or else not H.Found;
                  C.Position := H.Position;
                  C.Hit := False;
               end;
            elsif C.Position = 0 or else C.Position > Data.Length + 1 then
               --  Past the end is the end: a caret moved on from the last
               --  character stays there rather than failing the selection.
               C.Position := Data.Length + 1;
            end if;
         end Resolve;
         procedure Check_Appearance is
         begin
            Annotations.Get_Annotations (Doc, Page, Items, Log, Code, Cancel);
            Record_Diagnostics;
            Fixed := Code /= Success;
            for I in 1 .. Items.Length loop
               Fixed := Fixed or else Items.Element (I).Flags.No_Zoom or else Items.Element (I).Flags.No_Rotate;
            end loop;
            Value.Fixed := Value.Fixed or else Fixed;
         end Check_Appearance;

         procedure Append_Range is
         begin
            L := (if Page /= A then 1 elsif Item.First.Page = A then Value.First.Position else Value.Last.Position);
            R := (if Page /= B then Data.Length + 1 elsif Item.Last.Page = B then Value.Last.Position
                  else Value.First.Position);
            if Reveal then
               if Page > A then
                  Append (Value.Content, ASCII.LF & ASCII.FF & ASCII.LF);
               end if;
               Append (Value.Content, UTF.Encode (Selection.Range_Text (Data, L, R)));
               if Length (Value.Content) > Clipboard_Limit or else Index (Value.Content, [1 => ASCII.NUL]) > 0 then
                  Code := Resource_Limit_Exceeded;
                  return;
               end if;
            end if;
            if not Fixed and then Item.Kind = Select_Range then
               for Q of Selection.Range_Quads (Data, L, R) loop
                  if Value.Boxes.Last_Index = 4096 then
                     Code := Resource_Limit_Exceeded;
                     return;
                  end if;
                  Value.Boxes.Append (Region'(Page, Q));
               end loop;
            end if;
         end Append_Range;

      begin

         Check_Appearance;
         List.Build (Doc, Page, Log, Code, Mode => Display_Lists.Best_Effort, Cancel => Cancel, Layers => Layers);
         Record_Diagnostics;
         if Code not in Success | Incomplete_Rendering then
            return;
         end if;
         Value.Partial := Value.Partial or else not List.Is_Complete;
         Pdflib.Text.Extract (List, Data, Log, Code, (Include_Invisible => Item.Invisible,
                              Max_Characters => 65_536, others => <>), Cancel);
         Record_Diagnostics;
         if Code not in Success | Incomplete_Text | Truncated_Results then
            return;
         end if;
         Value.Partial := Value.Partial or else not Data.Is_Complete or else Code /= Success;
         if Data.Length >= 65_536 or else Code = Truncated_Results then
            Code := Resource_Limit_Exceeded;
            return;
         end if;
         Code := Success;
         Value.Empty := Value.Empty and then Data.Length = 0;
         Resolve (Value.First);
         Resolve (Value.Last);
         if Value.Miss or else Code /= Success then
            return;
         end if;
         Append_Range;
      end Extract;
      --  The page's text in the order and shape the export gives it, to be wrapped to the window.
      procedure Lay_Out (Page : Positive) is
         List : Display_Lists.Display_List;
         Data : Pdflib.Text.Extracted_Text;
      begin
         List.Build (Doc, Page, Log, Code, Mode => Display_Lists.Best_Effort, Annotations => False, Cancel => Cancel,
                     Layers => Layers);
         Record_Diagnostics;
         if Code in Success | Incomplete_Rendering then
            Value.Partial := Code = Incomplete_Rendering;
            Pdflib.Text.Extract (List, Data, Log, Code, (Include_Invisible => False, others => <>));
            Record_Diagnostics;
         end if;
         if Code in Success | Incomplete_Text | Incomplete_Rendering then
            Value.Partial := Value.Partial or else Code /= Success;
            Value.Empty := Data.Length = 0;
            Viewer_Document_Files.Add_Page (List, Data, Viewer_Document_Files.Picture_Vectors.Empty_Vector,
                                            Value.Layout);
            Code := Success;
         end if;
      end Lay_Out;
   begin
      Value := (Kind => Item.Kind, First => Item.First, Last => Item.Last, others => <>);
      if Item.Kind = Find then
         Scan;
      elsif B > Pages.Count (Doc) or else B - A >= 32 then
         Code := Resource_Limit_Exceeded;
      elsif Item.Kind in Read_Aloud | Reflow and then not Reveal then
         Code := Invalid_State;
      elsif Item.Kind = Reflow then
         Lay_Out (A);
      else
         Value.Empty := True;
         for Page in A .. B loop
            Extract (Page);
            if Code /= Success or else Value.Miss then
               Value.Content := Null_Unbounded_String;
               Value.Boxes.Clear;
               exit;
            end if;
         end loop;
      end if;
   end Run;
end Viewer_Text;
