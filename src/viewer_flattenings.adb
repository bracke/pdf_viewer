with Ada.Containers.Vectors;
with Hostkit.Fs;
with Pdflib.Contexts;
with Pdflib.Documents;
with Pdflib.Page_Copies.Flattenings;
with Pdflib.Security;
with Viewer_Copies;
with Viewer_Sources;
with Viewer_Stamp_Text;

package body Viewer_Flattenings is

   package Local renames Viewer_State;
   package Flat renames Pdflib.Page_Copies.Flattenings;
   package Copies renames Pdflib.Annotation_Copies;
   use type Pdflib.Byte;
   package Byte_Vectors is new Ada.Containers.Vectors (Positive, Pdflib.Byte);
   use type Pdflib.Status;
   use type Local.Outcome;

   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path, Fonts : String;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector; Replace : Boolean) return Viewer_State.Outcome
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
         Marked  : Pdflib.Documents.Document;
         Written : Pdflib.Status := Pdflib.Success;
         Ignored : Pdflib.Status;
         Done    : Flat.Report;
         Present : constant Boolean := not Hostkit.Fs.Entry_Is_Absent (Path);
         Lock    : aliased Pdflib.Security.Protection;
         With_Marks : constant Boolean := Viewer_Copies.Has_Marks (Value, Fills);
         Bytes   : Byte_Vectors.Vector;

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
            Flat.Write ((if With_Marks then Marked else Doc), Emit'Access, Written, Done, Protect => Lock'Access);
            Ok := Written = Pdflib.Success;
         end Fill;
      begin
         Viewer_Copies.Open (Source, Value.Digest, Input, Library, Doc, Check, Repair => Value.Repair, Unlock => True,
                             Lock => Lock'Access);
         if Check /= Local.Ready then
            return Check;
         elsif not Viewer_Copies.May (Doc, Viewer_Copies.Modify) then
            return Local.Refused;
         end if;
         Doc.Set_Standard_Font_Directory (Fonts, Ignored);
         if With_Marks then
            --  The marks, field values and annotation changes first, as the copy with marks has them, in memory.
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
               --  A copy of a document that opens only with its password opens only with it as well.
               Pdflib.Documents.Open_Memory (Marked, Data, Library, Written, Repair => False);
            end;
            if Written /= Pdflib.Success then
               return Local.Refused;
            end if;
            Marked.Set_Standard_Font_Directory (Fonts, Ignored);
         end if;
         if Viewer_Files.Write_Parts (Path, Present and then Replace, Fill'Access) then
            return Local.Ready;
         end if;
         return (if Written in Pdflib.Unsupported_Feature | Pdflib.Invalid_Argument | Pdflib.Resource_Limit_Exceeded
                 then Local.Refused else Local.Failed);
      end;
   end Save;

end Viewer_Flattenings;
