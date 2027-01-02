with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Ada.Strings.Wide_Wide_Unbounded;
with Pdflib.Attachments;
with Pdflib.Diagnostics;
with Viewer_Details;

package body Viewer_Attachments is
   use type Pdflib.Status;
   package UTF renames Ada.Strings.UTF_Encoding.Wide_Wide_Strings;

   procedure Read
     (Doc : Pdflib.Documents.Document; Cancel : Pdflib.Cancellation.Token_Access; Value : out Lists.Vector;
      Partial : out Boolean)
   is
      Found : Pdflib.Attachments.Attachment_List;
      Log : Pdflib.Diagnostics.Diagnostic_List;
      Code : Pdflib.Status;
   begin
      Value.Clear;
      Pdflib.Attachments.Get_Attachments (Doc, Found, Log, Code, Cancel);
      Partial := Code /= Pdflib.Success or else Found.Length > Most_Attachments;
      if Code /= Pdflib.Success then
         return;
      end if;
      for I in 1 .. Natural'Min (Found.Length, Most_Attachments) loop
         declare
            Info : constant Pdflib.Attachments.Attachment_Info := Found.Element (I);
         begin
            Value.Append
              (Summary'(Index => I, Name => Viewer_Details.Safe (Info.Name),
                        Description => Viewer_Details.Safe (Info.Description), Size => Info.Size,
                        Size_Known => Info.Size_Known, Page => Info.Page, Placed => Info.Placed,
                        Rect => Info.Rect, Embedded => Info.Embedded,
                        Exact => Ada.Strings.Unbounded.To_Unbounded_String
                          (Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode
                             (Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (Info.Name))),
                        Listed => Pdflib.Attachments."=" (Info.Source, Pdflib.Attachments.Document_Files)));
         end;
      end loop;
   end Read;

   function File_Name (Name : String) return String is
      Text : Wide_Wide_String := UTF.Decode (Name);
      First : Positive := Text'First;
      Result : Ada.Strings.Wide_Wide_Unbounded.Unbounded_Wide_Wide_String;
   begin
      for I in Text'Range loop
         if Text (I) in '/' | '\' then
            First := I + 1;
         end if;
      end loop;
      for C of Text (First .. Text'Last) loop
         if Wide_Wide_Character'Pos (C) < 32 or else Wide_Wide_Character'Pos (C) in 127 .. 159
           or else C in ':' | '*' | '?' | '"' | '<' | '>' | '|'
         then
            C := '_';
         end if;
         declare
            Longer : constant String := UTF.Encode (Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (Result) & C);
         begin
            exit when Longer'Length > 120;
         end;
         Ada.Strings.Wide_Wide_Unbounded.Append (Result, C);
      end loop;
      declare
         Plain : constant String := UTF.Encode (Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (Result));
      begin
         return (if Plain in "" | "." | ".." then "attachment" else Plain);
      end;
   exception
      when Ada.Strings.UTF_Encoding.Encoding_Error => return "attachment";
   end File_Name;
end Viewer_Attachments;
