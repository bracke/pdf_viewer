with Hostkit.Fs;
with Pdflib.Contexts;
with Pdflib.Documents;
with Pdflib.Page_Copies.Compactions;
with Pdflib.Security;
with Viewer_Copies;
with Viewer_Sources;

package body Viewer_Compactions is

   package Local renames Viewer_State;
   package Small renames Pdflib.Page_Copies.Compactions;
   use type Pdflib.Status;
   use type Local.Outcome;

   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path, Fonts : String;
      Keep_Images, Replace : Boolean; Resolution : Positive := 150; Quality : Positive := 75)
      return Viewer_State.Outcome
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
         Ignored : Pdflib.Status;
         Done    : Small.Report;
         Present : constant Boolean := not Hostkit.Fs.Entry_Is_Absent (Path);
         Lock    : aliased Pdflib.Security.Protection;
         Choice  : constant Small.Options :=
           (Images => (if Keep_Images then Small.Keep_Images else Small.Reduce_Images),
            Resolution => Resolution, Quality => Quality);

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
            Small.Write (Doc, Choice, Emit'Access, Written, Done, Protect => Lock'Access);
            Ok := Written = Pdflib.Success;
         end Fill;
      begin
         Viewer_Copies.Open (Source, Value.Digest, Input, Library, Doc, Check, Repair => Value.Repair, Unlock => True,
                             Lock => Lock'Access);
         if Check /= Local.Ready then
            return Check;
         end if;
         --  Without the standard fonts a page drawing with them cannot be read in full, and no picture is scaled.
         Doc.Set_Standard_Font_Directory (Fonts, Ignored);
         if Viewer_Files.Write_Parts (Path, Present and then Replace, Fill'Access) then
            return Local.Ready;
         end if;
         return (if Written in Pdflib.Unsupported_Feature | Pdflib.Resource_Limit_Exceeded then Local.Refused
                 else Local.Failed);
      end;
   end Save;

end Viewer_Compactions;
