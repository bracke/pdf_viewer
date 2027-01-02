with Ada.Calendar.Formatting;
with Ada.Calendar.Time_Zones;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Ada.Strings.Fixed;
with Pdflib.Diagnostics;
with Pdflib.Metadata;
with Pdflib.Pages;
package body Viewer_Details is
   use Ada.Strings.Unbounded;
   use Pdflib;
   use type Navigation.Target_Kind, Forms.Value_Kind, Forms.Field_Kind;
   package Wide renames Ada.Strings.Wide_Wide_Unbounded;
   package UTF renames Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
   function Web (URI : String) return Boolean is
      Start, Stop : Natural;
      Letters, Dot : Boolean := False;
      Size : Natural := 0;
      function Valid_Host return Boolean is
      begin
         Stop := Start;
         for I in Start .. URI'Last loop
            if URI (I) in '/' | '?' | '#' then
               exit;
            elsif URI (I) = '.' then
               if Size = 0 or else URI (I - 1) = '-' then
                  return False;
               end if;
               Dot := True;
               Letters := False;
               Size := 0;
            else
               if URI (I) not in 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '-'
                 or else (Size = 0 and then URI (I) = '-')
               then
                  return False;
               end if;
               Size := Size + 1;
               if Size > 63 then
                  return False;
               end if;
               Letters := Letters or else URI (I) in 'a' .. 'z' | 'A' .. 'Z';
            end if;
            Stop := I + 1;
         end loop;
         return Letters and then Dot and then Stop - Start <= 253 and then URI (Stop - 1) /= '-';
      end Valid_Host;
   begin
      if URI'Length not in 10 .. 512 then
         return False;
      elsif URI (URI'First .. URI'First + 7) = "https://" then
         Start := URI'First + 8;
      elsif URI (URI'First .. URI'First + 6) = "http://" then
         Start := URI'First + 7;
      else
         return False;
      end if;
      if not Valid_Host then
         return False;
      end if;
      while Stop <= URI'Last loop
         if URI (Stop) in 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '/' | '?' | '#' | '=' | '&' | '-' | '_' | '.' | '~'
         then
            Stop := Stop + 1;
         elsif Stop + 2 <= URI'Last and then URI (Stop .. Stop + 2) = "%20" then
            Stop := Stop + 3;
         else
            return False;
         end if;
      end loop;
      return True;
   end Web;

   --  A date in UTC as YYYY-MM-DD HH:MM:SS, or blank when it is absent, invalid or outside Ada.Calendar's years.
   function Date_Key (Date : Pdflib.Metadata.Date_Value) return String is
      Blank : constant String (1 .. 19) := [others => ' '];
   begin
      if not Date.Present or else not Date.Valid or else Date.Year not in Ada.Calendar.Year_Number then
         return Blank;
      end if;
      return Ada.Calendar.Formatting.Image
        (Ada.Calendar.Formatting.Time_Of
           (Date.Year, Date.Month, Date.Day, Date.Hour, Date.Minute, Date.Second, 0.0,
            Time_Zone => Ada.Calendar.Time_Zones.Time_Offset
              (if Pdflib.Metadata."=" (Date.Zone, Pdflib.Metadata.Offset) then Date.Offset_Minutes else 0)));
   exception
      when Ada.Calendar.Time_Error | Constraint_Error =>  --  AQ: audited exception boundary. No such day: blank.
         return Blank;
   end Date_Key;

   function Safe (Input : Wide.Unbounded_Wide_Wide_String) return Unbounded_String is
      Value : Wide_Wide_String (1 .. Natural'Min (160, Wide.Length (Input)));
   begin
      for I in Value'Range loop
         Value (I) := Wide.Element (Input, I);
         if Wide_Wide_Character'Pos (Value (I)) in 0 .. 31 | 127 .. 159 | 16#2028# .. 16#202E# | 16#2066# .. 16#2069#
         then
            Value (I) := ' ';
         end if;
      end loop;
      return To_Unbounded_String (UTF.Encode (Value));
   end Safe;

   procedure Read
     (Doc : Pdflib.Documents.Document; Page : Positive; Cancel : Pdflib.Cancellation.Token_Access; Value : out Panel)
   is
      Log : Diagnostics.Diagnostic_List;
      Code : Status;
      Tag : Wide.Unbounded_Wide_Wide_String;
      Found : Boolean;
      Version : constant Metadata.Pdf_Version := Metadata.Effective_Version (Doc);
      Outline_Items : Navigation.Outline_List;
      Links : Navigation.Link_List;
      Features : Navigation.Document_Features;
      Details : Metadata.Document_Info;
      Notes : Annotations.Annotation_List;
      Form : Forms.Form_Info;
      Fields : Forms.Field_List;
      function OK return Boolean is
      begin
         Value.Partial := Value.Partial or else Code /= Success;
         return Code = Success;
      end OK;
      function Limit (N : Natural) return Natural is
      begin
         Value.Partial := Value.Partial or else N > 64;
         return Natural'Min (N, 64);
      end Limit;
      function Target (T : Navigation.Link_Target) return Navigation.Link_Target is
         D : Navigation.Destination;
      begin
         if T.Kind = Navigation.Internal_Destination and then T.Destination.Valid
           and then T.Destination.Page in 1 .. Pages.Count (Doc)
         then
            D := T.Destination;
            D.Name := Null_Unbounded_String;
            return (Kind => T.Kind, Destination => D, others => <>);
         elsif T.Kind = Navigation.External_URI and then T.URI_Is_ASCII and then Length (T.URI) <= 512
           and then Web (To_String (T.URI))
         then
            return (Kind => T.Kind, URI => T.URI, others => <>);
         end if;
         return (others => <>);
      end Target;
      procedure Read_Summary is
      begin
         Navigation.Get_Page_Label (Doc, Page, Tag, Found, Log, Code, Cancel);
         if OK and then Found then
            Value.Label := Safe (Tag);
         end if;
         Navigation.Get_Features (Doc, Features, Log, Code, Cancel);
         if OK then
            Value.Inert_Activity := Features.Document_Actions or else Features.JavaScript
              or else Features.Open_Action.Kind /= Navigation.No_Target or else Features.Embedded_Files;
         end if;
      end Read_Summary;

      procedure Read_Fields is
      begin
         Forms.Get_Fields (Doc, Form, Fields, Log, Code, Cancel);
         if OK then
            for I in 1 .. Limit (Fields.Length) loop
               declare
                  F : constant Forms.Field_Info := Fields.Element (I);
                  Item : Row := (Category => Field, Caption => Safe (F.Full_Name), Level => F.Level,
                                 Field_Name =>
                                   To_Unbounded_String (UTF.Encode (Wide.To_Wide_Wide_String (F.Full_Name))),
                                 Withheld => F.Password or else F.Value.Kind = Forms.Withheld, others => <>);
               begin
                  if not Item.Withheld then
                     Append (Item.Caption, "  ");
                     Append (Item.Caption, Safe (F.Value.Text));
                  end if;
                  Value.Entries.Append (Item);
               end;
            end loop;
         end if;
      end Read_Fields;

      --  The page's widgets that can be filled in: text, choice, check box and radio fields that are neither
      --  read only nor passwords.
      procedure Read_Widgets is
         Widgets : Forms.Widget_List;
         Count : Natural := 0;
         function Exact (Text : Wide.Unbounded_Wide_Wide_String) return Unbounded_String is
           (To_Unbounded_String (UTF.Encode (Wide.To_Wide_Wide_String (Text))));
      begin
         Forms.Get_Widgets (Doc, Page, Widgets, Log, Code, Cancel);
         if not OK then
            return;
         end if;
         for I in 1 .. Widgets.Length loop
            declare
               W : constant Forms.Widget_Info := Widgets.Element (I);
               Item : Row := (Category => Widget, Caption => Safe (W.Value.Text), Bounds => W.Rect,
                              Position => W.Position,
                              Locked => W.Read_Only, Locked_Text => True,
                              Field_Name => Exact (W.Field_Name), Form_Kind => W.Kind, Flags => W.Flags,
                              On_State => Exact (W.On_State), Max_Length => W.Max_Length, others => <>);
            begin
               if not W.Read_Only and then not W.Password and then W.Value.Kind /= Forms.Withheld
                 and then (W.Kind in Forms.Text | Forms.Choice
                           or else (W.Kind = Forms.Button and then Wide.Length (W.On_State) > 0
                                    and then (W.Flags / Forms.Pushbutton_Flag) mod 2 = 0))
                 and then Wide.Length (W.Field_Name) in 1 .. 1_024
               then
                  Item.State := (if W.Kind = Forms.Button then Exact (W.State) else Exact (W.Value.Text));
                  for J in 1 .. Natural'Min (W.Options, 256) loop
                     Append (Item.Choices, Exact (Widgets.Option (I, J).Export) & ASCII.HT
                             & Safe (Widgets.Option (I, J).Display) & ASCII.LF);
                  end loop;
                  Count := Count + 1;
                  exit when Count > 256;
                  Value.Entries.Append (Item);
               end if;
            end;
         end loop;
      end Read_Widgets;

   begin
      Value := (Page => Page, Version => To_Unbounded_String
                ("PDF" & Version.Major'Image & "." & Ada.Strings.Fixed.Trim (Version.Minor'Image, Ada.Strings.Left)),
                others => <>);
      Read_Summary;
      Navigation.Get_Outline (Doc, Outline_Items, Log, Code, Cancel);
      if OK then
         for I in 1 .. Limit (Outline_Items.Length) loop
            declare
               O : constant Navigation.Outline_Item := Outline_Items.Element (I);
            begin
               Value.Entries.Append (Row'(Outline, Safe (O.Title.Text), O.Level, (others => <>),
                                          Target (O.Target), False, others => <>));
            end;
         end loop;
      end if;
      Navigation.Get_Links (Doc, Page, Links, Log, Code, Cancel);
      if OK then
         for I in 1 .. Limit (Links.Length) loop
            declare
               L : constant Navigation.Link := Links.Element (I);
               T : constant Navigation.Link_Target := Target (L.Target);
            begin
               --  Its place in /Annots lets copies leave it out or give it another target.
               Value.Entries.Append (Row'(Link, T.URI, 1, L.Rect, T, False, Position => L.Annotation,
                                          Locked_Text => True, others => <>));
            end;
         end loop;
      end if;
      Annotations.Get_Annotations (Doc, Page, Notes, Log, Code, Cancel);
      if OK then
         for I in 1 .. Limit (Notes.Length) loop
            declare
               A : constant Annotations.Annotation_Info := Notes.Element (I);
               Whole : constant String := UTF.Encode (Wide.To_Wide_Wide_String (A.Contents.Text));
            begin
               Value.Entries.Append
                 (Row'(Category => Annotation, Caption => Safe (A.Contents.Text), Bounds => A.Rect,
                       Level => (if A.Reply_To > 0 then 2 else 1),
                       Position => (if A.Kind in Annotations.Widget | Annotations.Popup then 0 else A.Position),
                       Locked => A.Flags.Locked, Locked_Text => A.Flags.Locked_Contents,
                       Recolourable => A.Kind in Annotations.Text | Annotations.Line | Annotations.Square
                         | Annotations.Circle | Annotations.Polygon | Annotations.Poly_Line | Annotations.Highlight
                         | Annotations.Underline | Annotations.Squiggly | Annotations.Strike_Out | Annotations.Ink
                         | Annotations.Caret,
                       Full_Text => To_Unbounded_String (if Whole'Length <= 4096 then Whole else ""),
                       Author => Safe (A.Author.Text), Note_Kind => A.Kind, Review => A.State,
                       Modified => Date_Key (A.Modified), others => <>));
            end;
         end loop;
      end if;
      Read_Fields;
      Read_Widgets;
      if not Cancellation.Is_Requested (Cancel.all) then
         Metadata.Get_Info (Doc, Details, Log, Code);
         if OK then
            for V of Details.Texts loop
               if V.Present then
                  Value.Entries.Append (Row'(Category => Information, Caption => Safe (V.Text), others => <>));
               end if;
            end loop;
         end if;
      end if;
   end Read;
end Viewer_Details;
