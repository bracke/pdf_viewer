with Hostkit.Fs;
with Pdflib.Contexts;
with Pdflib.Documents;
with Pdflib.Security;
with Viewer_Copies;
with Viewer_Sources;

package body Viewer_Redactions is

   package Local renames Viewer_State;
   package Red renames Pdflib.Page_Copies.Redactions;
   use type Pdflib.Status;
   use type Local.Outcome;

   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path, Fonts : String;
      Areas : Pdflib.Page_Copies.Redactions.Area_Vectors.Vector; Replace : Boolean) return Viewer_State.Outcome
   is
      Check : Local.Outcome;
   begin
      if Areas.Is_Empty then
         return Local.Refused;
      end if;
      Check := Local.Target (Store, Source, Path, "pdf", Replace);
      if Check /= Local.Ready then
         return Check;
      end if;
      declare
         Input   : aliased Viewer_Sources.File;
         Library : Pdflib.Contexts.Context;
         Doc     : Pdflib.Documents.Document;
         Written : Pdflib.Status := Pdflib.Success;
         Ignored : Pdflib.Status;
         Removed : Red.Report;
         Present : constant Boolean := not Hostkit.Fs.Entry_Is_Absent (Path);
         Lock    : aliased Pdflib.Security.Protection;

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
            Red.Write (Doc, Areas, Emit'Access, Written, Removed, Protect => Lock'Access);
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
         --  Without the standard fonts a page drawing with them cannot be read in full, and is refused.
         Doc.Set_Standard_Font_Directory (Fonts, Ignored);
         if Viewer_Files.Write_Parts (Path, Present and then Replace, Fill'Access) then
            return Local.Ready;
         end if;
         return (if Written in Pdflib.Unsupported_Feature | Pdflib.Invalid_Argument | Pdflib.Resource_Limit_Exceeded
                 then Local.Refused else Local.Failed);
      end;
   end Save;

end Viewer_Redactions;
