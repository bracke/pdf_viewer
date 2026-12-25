with Ada.Strings.Wide_Wide_Unbounded;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Ada.Strings.Fixed;
with Pdflib.Annotations;
with Pdflib.Diagnostics;
with Pdflib.Forms;
with Pdflib.Metadata;
with Pdflib.Pages;
package body Viewer_Details is
   use Ada.Strings.Unbounded;
   use Pdflib;
   use type Navigation.Target_Kind, Forms.Value_Kind;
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
                                          Target (O.Target), False));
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
               Value.Entries.Append (Row'(Link, T.URI, 1, L.Rect, T, False));
            end;
         end loop;
      end if;
      Annotations.Get_Annotations (Doc, Page, Notes, Log, Code, Cancel);
      if OK then
         for I in 1 .. Limit (Notes.Length) loop
            declare
               A : constant Annotations.Annotation_Info := Notes.Element (I);
            begin
               Value.Entries.Append (Row'(Category => Annotation, Caption => Safe (A.Contents.Text),
                                          Bounds => A.Rect, others => <>));
            end;
         end loop;
      end if;
      Read_Fields;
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
