with Ada.Directories;
with Pdflib.Annotation_Copies;
with Pdflib.Contexts;
with Pdflib.Documents;
with Pdflib.Pages;
with Pdflib.Security;
with Viewer_Archival;
with Viewer_Compactions;
with Viewer_Copies;
with Viewer_Flattenings;
with Viewer_Folder_Search;
with Viewer_Linearizations;
with Viewer_Page_Copies;
with Viewer_Sessions;
with Viewer_Sources;
with Viewer_State;

package body Viewer_Batch is
   package D renames Ada.Directories;
   package Local renames Viewer_State;
   use type Pdflib.Status, Pdflib.Cancellation.Token_Access, Ada.Directories.File_Size, Ada.Directories.File_Kind;
   use type Local.Outcome;

   --  Opens the PDF at Path as pdflib reads it, for its fingerprint; False when it is too large, damaged, protected
   --  or without pages.
   function Probe (Path : String; Value : out Local.Snapshot) return Boolean is
      Hex : constant String := "0123456789abcdef";
      Input : aliased Viewer_Sources.File;
      Library : Pdflib.Contexts.Context;
      Doc : Pdflib.Documents.Document;
      Result : Pdflib.Status;
      Hash : Pdflib.Documents.Source_Digest;
   begin
      Value := (others => <>);
      if D.Size (Path) > Viewer_Folder_Search.Largest_File then
         return False;
      end if;
      Input.Acquire (Path, Result);
      if Result = Pdflib.Success then
         Library.Create (Result => Result);
      end if;
      if Result = Pdflib.Success then
         Doc.Open_Source (Input'Unchecked_Access, Library, Result, Repair => True);
      end if;
      --  Protected documents are not opened with a password.
      if Result /= Pdflib.Success or else Pdflib.Security.Info (Doc).Encrypted or else Pdflib.Pages.Count (Doc) = 0
      then
         return False;
      end if;
      Doc.Fingerprint (Hash, Result);
      if Result /= Pdflib.Success then
         return False;
      end if;
      for I in Hash'Range loop
         Value.Digest (2 * I - 1) := Hex (1 + Natural (Hash (I)) / 16);
         Value.Digest (2 * I) := Hex (1 + Natural (Hash (I)) mod 16);
      end loop;
      Value.Pages := Pdflib.Pages.Count (Doc);
      Value.Repair := Doc.Was_Repaired;
      return True;
   exception
      --  AQ: a file that goes away or cannot be read while it is looked at is passed over.
      when D.Name_Error | D.Use_Error =>
         return False;
   end Probe;

   --  Whether Path is below Folder.
   function Below (Path, Folder : String) return Boolean is
     (Path'Length > Folder'Length + 1
      and then Path (Path'First .. Path'First + Folder'Length - 1) = Folder
      and then Path (Path'First + Folder'Length) in '/' | '\');

   function Run
     (Store : Viewer_Files.Owner; Folder, Target, Fonts : String; Kind : Action;
      Part : Pdflib.Archival_Copies.Level; Covered : out Summary;
      Stamp : Pdflib.Page_Copies.Stamping := (others => <>);
      Fonts_For_Stamp : Viewer_Stamp_Text.Font_Lists.Vector := Viewer_Stamp_Text.Font_Lists.Empty_Vector;
      Shrink : Positive := 150; Quality : Positive := 75;
      Cancel : Pdflib.Cancellation.Token_Access := null) return Outcome
   is
      Files : Viewer_Folder_Search.Path_Vectors.Vector;
      Complete : Boolean;
      No_Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector;
      --  A protected batch's passwords, taken from their holders once and given to each file's copy in turn.
      Opening, Owner : Viewer_Sessions.Secret;
      Has_Opening, Has_Owner : Boolean := False;
      procedure Hold_Copies is
         procedure Hold_Into (Holder : in out Viewer_Copies.Key_Holder; From : Viewer_Sessions.Secret) is
            Fresh : Viewer_Sessions.Secret;
            procedure Set (Text : String) is
               Accepted : Boolean;
            begin
               Viewer_Sessions.Set (Fresh, Text, Accepted);
            end Set;
         begin
            Viewer_Sessions.Use_Text (From, Set'Access);
            Holder.Hold (Fresh);
         end Hold_Into;
      begin
         Viewer_Copies.New_Key.Drop;
         Viewer_Copies.New_Owner_Key.Drop;
         if Has_Opening then
            Hold_Into (Viewer_Copies.New_Key, Opening);
         end if;
         if Has_Owner then
            Hold_Into (Viewer_Copies.New_Owner_Key, Owner);
         end if;
      end Hold_Copies;
      --  The passwords wiped, held or not.
      procedure Wipe is
      begin
         Viewer_Copies.New_Key.Drop;
         Viewer_Copies.New_Owner_Key.Drop;
         Viewer_Sessions.Clear (Opening);
         Viewer_Sessions.Clear (Owner);
      end Wipe;
      function Ended (How : Outcome) return Outcome is
      begin
         Wipe;
         return How;
      end Ended;
      function Protect (Value : Local.Snapshot; Path, Output : String) return Local.Outcome is
      begin
         Hold_Copies;
         return Viewer_Page_Copies.Save_Protected (Store, Value, Path, Output, False, Remove => False);
      end Protect;
   begin
      Covered := (others => <>);
      if Kind = Password_Protected then
         Viewer_Copies.New_Key.Take (Opening, Has_Opening);
         Viewer_Copies.New_Owner_Key.Take (Owner, Has_Owner);
      end if;
      if Folder = "" or else not D.Exists (Folder) or else D.Kind (Folder) /= D.Directory then
         return Ended (No_Folder);
      elsif Target = "" then
         return Ended (Bad_Target);
      end if;
      declare
         Root : constant String := D.Full_Name (Folder);
         Out_Root : constant String := D.Full_Name (Target);
      begin
         if Out_Root = Root then
            return Ended (Bad_Target);
         elsif D.Exists (Out_Root) and then D.Kind (Out_Root) /= D.Directory then
            return Ended (Bad_Target);
         elsif not D.Exists (Out_Root) then
            D.Create_Path (Out_Root);
         end if;
         Viewer_Folder_Search.Collect (Root, Files, Complete);
         Covered.Complete := Complete;
         for Path of Files loop
            if Cancel /= null and then Pdflib.Cancellation.Is_Requested (Cancel.all) then
               return Ended (Stopped);
            end if;
            --  A copy an earlier batch wrote below the folder is not copied again.
            if not Below (Path, Out_Root) then
               declare
                  --  The path below Folder begins with its separator.
                  Output : constant String := Out_Root & Path (Path'First + Root'Length .. Path'Last);
                  Value : Local.Snapshot;
                  Done : Local.Outcome := Local.Failed;
                  Found : Pdflib.Archival_Copies.Report;
               begin
                  if Probe (Path, Value) then
                     D.Create_Path (D.Containing_Directory (Output));
                     Done :=
                       (case Kind is
                           when PDF_A =>
                              Viewer_Archival.Save (Store, Value, Path, Output, Fonts, No_Fills, False, Found, Part),
                           when Smaller =>
                              Viewer_Compactions.Save (Store, Value, Path, Output, Fonts, Keep_Images => False,
                                                       Resolution => Shrink, Quality => Quality,
                                                       Replace => False),
                           when Fast_Web_View =>
                              Viewer_Linearizations.Save (Store, Value, Path, Output, Fonts, No_Fills, False),
                           when Flattened =>
                              Viewer_Flattenings.Save (Store, Value, Path, Output, Fonts, No_Fills, False),
                           when Password_Protected =>
                              Protect (Value, Path, Output),
                           when Watermarked =>
                              Viewer_Page_Copies.Save_Stamped (Store, Value, Path, Output, Stamp, False,
                                                               Fonts_For_Stamp));
                  end if;
                  if Done = Local.Ready then
                     Covered.Written := Covered.Written + 1;
                  elsif Done = Local.Refused then
                     Covered.Refused := Covered.Refused + 1;
                  else
                     Covered.Skipped := Covered.Skipped + 1;
                  end if;
               exception
                  --  AQ: a folder for the copy that cannot be made passes the file over.
                  when D.Name_Error | D.Use_Error =>
                     Covered.Skipped := Covered.Skipped + 1;
               end;
            end if;
         end loop;
      end;
      return Ended (Done);
   exception
      --  AQ: a target that cannot be made.
      when D.Name_Error | D.Use_Error =>
         return Ended (Bad_Target);
      when others =>  --  AQ: audited exception boundary. Wipe the passwords and propagate.
         Wipe;
         raise;
   end Run;

end Viewer_Batch;
