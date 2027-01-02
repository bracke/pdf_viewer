with Ada.Containers.Vectors;
with Ada.Strings.Fixed;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Ada.Strings.Wide_Wide_Unbounded;
with Hostkit.Fs;
with Pdflib.Contexts;
with Pdflib.Diagnostics;
with Pdflib.Documents;
with Pdflib.Metadata;
with Viewer_Copies;
with Viewer_Sources;
with Viewer_Stamp_Text;

package body Viewer_Accessibility is

   package Local renames Viewer_State;
   package Copies renames Pdflib.Annotation_Copies;
   use type Pdflib.Status;
   use type Local.Outcome;
   use type Pdflib.Byte;

   package Byte_Vectors is new Ada.Containers.Vectors (Positive, Pdflib.Byte);

   function Outcome_Of (Result : Pdflib.Status) return Local.Outcome is
     (if Result = Pdflib.Success then Local.Ready
      elsif Result in Pdflib.Unsupported_Feature | Pdflib.Invalid_Document | Pdflib.Resource_Limit_Exceeded
                    | Pdflib.Invalid_Argument
      then Local.Refused
      else Local.Failed);

   function Check
     (Source : String; Digest : Viewer_Sessions.Fingerprint; Repair : Boolean;
      Findings : out Pdflib.Accessibility.Report) return Viewer_State.Outcome
   is
      Input   : aliased Viewer_Sources.File;
      Library : Pdflib.Contexts.Context;
      Doc     : Pdflib.Documents.Document;
      Outcome : Local.Outcome;
      Result  : Pdflib.Status;
   begin
      Findings := [others => (others => <>)];
      Viewer_Copies.Open (Source, Digest, Input, Library, Doc, Outcome, Repair => Repair, Unlock => True);
      if Outcome /= Local.Ready then
         return Outcome;
      end if;
      Pdflib.Accessibility.Check (Doc, Findings, Result);
      return Outcome_Of (Result);
   end Check;

   function Figures
     (Source : String; Digest : Viewer_Sessions.Fingerprint; Repair : Boolean;
      Found : out Pdflib.Accessibility.Figure_Vectors.Vector;
      Known : out Properties) return Viewer_State.Outcome
   is
      Input    : aliased Viewer_Sources.File;
      Library  : Pdflib.Contexts.Context;
      Doc      : Pdflib.Documents.Document;
      Outcome  : Local.Outcome;
      Result   : Pdflib.Status;
      Listed   : Pdflib.Accessibility.Figure_Vectors.Vector;
      Info     : Pdflib.Metadata.Document_Info;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
   begin
      Found.Clear;
      Known := (others => <>);
      Viewer_Copies.Open (Source, Digest, Input, Library, Doc, Outcome, Repair => Repair, Unlock => True);
      if Outcome /= Local.Ready then
         return Outcome;
      end if;
      Pdflib.Accessibility.Figures (Doc, Listed, Result);
      if Result /= Pdflib.Success then
         return Outcome_Of (Result);
      end if;
      for F of Listed loop
         if F.Element /= 0 and then Ada.Strings.Unbounded.Length (F.Alternative) = 0 then
            Found.Append (F);
         end if;
      end loop;
      Pdflib.Metadata.Get_Info (Doc, Info, Messages, Result);
      if Result = Pdflib.Success then
         declare
            function Named (Key : Pdflib.Metadata.Info_Key) return Ada.Strings.Unbounded.Unbounded_String is
              (if Info.Texts (Key).Present
               then Ada.Strings.Unbounded.To_Unbounded_String
                 (Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode
                    (Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (Info.Texts (Key).Text)))
               else Ada.Strings.Unbounded.Null_Unbounded_String);
         begin
            Known := (Named (Pdflib.Metadata.Title), Named (Pdflib.Metadata.Author), Named (Pdflib.Metadata.Subject),
                      Named (Pdflib.Metadata.Keywords));
         end;
      end if;
      return Local.Ready;
   end Figures;

   function Valid_Language (Tag : String) return Boolean is
     (Tag'Length in 1 .. Copies.Max_Language and then Tag (Tag'First) in 'A' .. 'Z' | 'a' .. 'z'
      and then Tag (Tag'Last) /= '-'
      and then (for all C of Tag => C in 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | '-')
      and then Ada.Strings.Fixed.Index (Tag, "--") = 0);

   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector; Replace : Boolean;
      Fixes : Pdflib.Annotation_Copies.Document_Fixes) return Viewer_State.Outcome
   is
      Check : Local.Outcome;
   begin
      Check := Local.Target (Store, Source, Path, "pdf", Replace);
      if Check /= Local.Ready then
         return Check;
      end if;
      declare
         Input   : aliased Viewer_Sources.File;
         Library : Pdflib.Contexts.Context;
         Doc     : Pdflib.Documents.Document;
         Written : Pdflib.Status := Pdflib.Success;
         Present : constant Boolean := not Hostkit.Fs.Entry_Is_Absent (Path);
         Bytes   : Byte_Vectors.Vector;
         Items   : Copies.Markup_Vectors.Vector;

         procedure Collect (Data : Pdflib.Byte_Array) is
         begin
            for B of Data loop
               Bytes.Append (B);
            end loop;
         end Collect;

         procedure Fill (Put : not null access procedure (Data : String); Ok : out Boolean) is
            Text : String (1 .. Natural (Bytes.Length));
         begin
            for I in Text'Range loop
               Text (I) := Character'Val (Bytes (I));
            end loop;
            Put (Text);
            Ok := True;
         end Fill;
      begin
         --  An encrypted document opens with its password, and the update is encrypted with its key.
         Viewer_Copies.Open (Source, Value.Digest, Input, Library, Doc, Check, Repair => Value.Repair, Unlock => True);
         if Check /= Local.Ready then
            return Check;
         end if;
         Items := Viewer_Copies.Markups (Value);
         --  The copy is made before anything is written, so fixes pdflib refuses leave no file.
         Copies.Write (Doc, Items, Fills, Viewer_Copies.Edits (Value), Collect'Access, Written,
                       Font => Viewer_Stamp_Text.Appearance (Items, Fills, Viewer_Stamp_Text.Default_Fonts),
                       Fixes => Fixes);
         if Written /= Pdflib.Success then
            return Outcome_Of (Written);
         end if;
         return (if Viewer_Files.Write_Parts (Path, Present and then Replace, Fill'Access) then Local.Ready
                 else Local.Failed);
      end;
   end Save;

end Viewer_Accessibility;
