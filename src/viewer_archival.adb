with Ada.Containers.Vectors;
with Hostkit.Fs;
with Pdflib.Contexts;
with Pdflib.Documents;
with Viewer_Copies;
with Viewer_Sources;
with Viewer_Stamp_Text;

package body Viewer_Archival is

   package Local renames Viewer_State;
   package Copies renames Pdflib.Annotation_Copies;
   package Archive renames Pdflib.Archival_Copies;
   use type Pdflib.Byte;
   package Byte_Vectors is new Ada.Containers.Vectors (Positive, Pdflib.Byte);
   use type Pdflib.Status;
   use type Local.Outcome;

   function Check
     (Source : String; Digest : Viewer_Sessions.Fingerprint; Repair : Boolean; Fonts : String;
      Findings : out Pdflib.Archival_Copies.Report; Part : Pdflib.Archival_Copies.Level) return Viewer_State.Outcome
   is
      Input   : aliased Viewer_Sources.File;
      Library : Pdflib.Contexts.Context;
      Doc     : Pdflib.Documents.Document;
      Outcome : Local.Outcome;
      Result  : Pdflib.Status;
      Ignored : Pdflib.Status;
   begin
      Findings := [others => (others => <>)];
      Viewer_Copies.Open (Source, Digest, Input, Library, Doc, Outcome, Repair => Repair, Unlock => True);
      if Outcome /= Local.Ready then
         return Outcome;
      end if;
      Doc.Set_Standard_Font_Directory (Fonts, Ignored);
      Archive.Check (Doc, Findings, Result, Part => Part);
      return (if Result = Pdflib.Success then Local.Ready
              elsif Result in Pdflib.Unsupported_Feature | Pdflib.Invalid_Document | Pdflib.Resource_Limit_Exceeded
              then Local.Refused
              else Local.Failed);
   end Check;

   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path, Fonts : String;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector; Replace : Boolean;
      Findings : out Pdflib.Archival_Copies.Report; Part : Pdflib.Archival_Copies.Level) return Viewer_State.Outcome
   is
      Check : Local.Outcome;
   begin
      Findings := [others => (others => <>)];
      Check := Local.Target (Store, Source, Path, "pdf", Replace);
      if Check /= Local.Ready then
         return Check;
      end if;
      declare
         Input   : aliased Viewer_Sources.File;
         Library : Pdflib.Contexts.Context;
         Doc     : Pdflib.Documents.Document;
         Marked  : Pdflib.Documents.Document;
         Written : Pdflib.Status := Pdflib.Success;
         Ignored : Pdflib.Status;
         Present : constant Boolean := not Hostkit.Fs.Entry_Is_Absent (Path);
         With_Marks : constant Boolean := Viewer_Copies.Has_Marks (Value, Fills);
         Bytes   : Byte_Vectors.Vector;
         Found   : Archive.Report;

         procedure Collect (Data : Pdflib.Byte_Array) is
         begin
            for B of Data loop
               Bytes.Append (B);
            end loop;
         end Collect;

         procedure Fill (Put : not null access procedure (Data : String); Ok : out Boolean) is
            procedure Emit (Data : Pdflib.Byte_Array) is
               Text : String (1 .. Data'Length);
            begin
               for I in Text'Range loop
                  Text (I) := Character'Val (Data (Data'First + I - 1));
               end loop;
               Put (Text);
            end Emit;
         begin
            Archive.Write ((if With_Marks then Marked else Doc), Emit'Access, Found, Written, Part => Part);
            Ok := Written = Pdflib.Success;
         end Fill;
      begin
         --  An encrypted document opens with its password; the copy is in the clear, as PDF/A asks.
         Viewer_Copies.Open (Source, Value.Digest, Input, Library, Doc, Check, Repair => Value.Repair, Unlock => True);
         if Check /= Local.Ready then
            return Check;
         end if;
         Doc.Set_Standard_Font_Directory (Fonts, Ignored);
         if With_Marks then
            declare
               Items : constant Copies.Markup_Vectors.Vector := Viewer_Copies.Markups (Value);
            begin
               Copies.Write (Doc, Items, Fills, Viewer_Copies.Edits (Value), Collect'Access, Written,
                             Font => Viewer_Stamp_Text.Appearance (Items, Fills, Viewer_Stamp_Text.Default_Fonts));
            end;
            if Written /= Pdflib.Success then
               return (if Written in Pdflib.Unsupported_Feature | Pdflib.Invalid_Argument then Local.Refused
                       else Local.Failed);
            end if;
            declare
               Data : constant Pdflib.Byte_Array := [for I in 1 .. Natural (Bytes.Length) => Bytes (I)];
            begin
               Bytes.Clear;
               Pdflib.Documents.Open_Memory (Marked, Data, Library, Written, Repair => False);
            end;
            if Written /= Pdflib.Success then
               return Local.Refused;
            end if;
            Marked.Set_Standard_Font_Directory (Fonts, Ignored);
         end if;
         --  The problems are known before anything is written, so a copy that cannot be made leaves no file.
         Archive.Check ((if With_Marks then Marked else Doc), Found, Written, Part => Part);
         Findings := Found;
         if Written /= Pdflib.Success then
            return (if Written in Pdflib.Unsupported_Feature | Pdflib.Invalid_Document then Local.Refused
                    else Local.Failed);
         elsif not Archive.Can_Fix (Found, Part) then
            return Local.Refused;
         end if;
         if Viewer_Files.Write_Parts (Path, Present and then Replace, Fill'Access) then
            return Local.Ready;
         end if;
         return (if Written in Pdflib.Unsupported_Feature | Pdflib.Resource_Limit_Exceeded then Local.Refused
                 else Local.Failed);
      end;
   end Save;

end Viewer_Archival;
