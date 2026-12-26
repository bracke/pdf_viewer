with Ada.Strings.Fixed;
with Ada.Strings.Maps;
with Hostkit.Fs;
with Pdflib.Contexts;
with Pdflib.Documents;
with Pdflib.Pages;
with Viewer_Copies;
with Viewer_Sources;

package body Viewer_Page_Copies is

   package Copies renames Pdflib.Page_Copies;
   package Local renames Viewer_State;
   use type Pdflib.Status;
   use type Local.Outcome;

   function Parse (Text : String; Count : Positive; Pages : out Copies.Choice_Vectors.Vector) return Boolean is
      Separators : constant Ada.Strings.Maps.Character_Set := Ada.Strings.Maps.To_Set (",;");
      Seen : array (1 .. Count) of Boolean := [others => False];
      Clean : String (1 .. Text'Length);
      Last : Natural := 0;
      From : Positive := 1;

      --  A page number of 1 .. Count, or 0.
      function Number (Part : String) return Natural is
         Value : Natural := 0;
      begin
         if Part'Length = 0 or else Part'Length > 6 or else (for some C of Part => C not in '0' .. '9') then
            return 0;
         end if;
         Value := Natural'Value (Part);
         return (if Value in 1 .. Count then Value else 0);
      end Number;

      function Add (Page : Positive) return Boolean is
      begin
         if Seen (Page) or else Natural (Pages.Length) >= Copies.Max_Pages then
            return False;
         end if;
         Seen (Page) := True;
         Pages.Append (Copies.Page_Choice'(Source => 1, Page => Page));
         return True;
      end Add;

      function Entry_Of (Part : String) return Boolean is
         Dash : constant Natural := Ada.Strings.Fixed.Index (Part, "-");
      begin
         if Dash = 0 then
            return Number (Part) > 0 and then Add (Number (Part));
         end if;
         declare
            Low : constant Natural := Number (Part (Part'First .. Dash - 1));
            High : constant Natural := Number (Part (Dash + 1 .. Part'Last));
         begin
            if Low = 0 or else High = 0 then
               return False;
            end if;
            for P in Natural'Min (Low, High) .. Natural'Max (Low, High) loop
               if not Add (if Low <= High then P else Low + High - P) then
                  return False;
               end if;
            end loop;
            return True;
         end;
      end Entry_Of;
   begin
      Pages.Clear;
      for C of Text loop
         if C /= ' ' then
            Last := Last + 1;
            Clean (Last) := C;
         end if;
      end loop;
      if Last = 0 then
         return False;
      end if;
      loop
         declare
            Stop : constant Natural := Ada.Strings.Fixed.Index (Clean (From .. Last), Separators);
            To : constant Natural := (if Stop = 0 then Last else Stop - 1);
         begin
            if not Entry_Of (Clean (From .. To)) then
               Pages.Clear;
               return False;
            end if;
            exit when Stop = 0;
            From := Stop + 1;
            if From > Last then
               Pages.Clear;
               return False;
            end if;
         end;
      end loop;
      return True;
   end Parse;

   function All_Pages (Count : Positive) return String is
      Image : constant String := Count'Image;
   begin
      return (if Count = 1 then "1" else "1-" & Image (Image'First + 1 .. Image'Last));
   end All_Pages;

   --  Whether Path may be written: it may be neither source nor in the private directory.
   function Target (Store : Viewer_Files.Owner; Source, Other, Path : String; Replace : Boolean)
                    return Local.Outcome is
      Check : constant Local.Outcome := Local.Target (Store, Source, Path, "pdf", Replace);
   begin
      return (if Check = Local.Ready and then Other /= "" then Local.Target (Store, Other, Path, "pdf", Replace)
              else Check);
   end Target;

   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Other, Path : String;
      Pages : Copies.Choice_Vectors.Vector; Replace : Boolean) return Viewer_State.Outcome
   is
      Check : Local.Outcome;
   begin
      if Value.Encrypted or else (Other = "" and then Pages.Is_Empty) then
         return Local.Refused;
      end if;
      Check := Target (Store, Source, Other, Path, Replace);
      if Check /= Local.Ready then
         return Check;
      end if;
      declare
         Input, Extra : aliased Viewer_Sources.File;
         Library, Extra_Library : Pdflib.Contexts.Context;
         Doc, Appended : Pdflib.Documents.Document;
         Written : Pdflib.Status := Pdflib.Success;
         Present : constant Boolean := not Hostkit.Fs.Entry_Is_Absent (Path);
         Chosen : Copies.Choice_Vectors.Vector := (if Other = "" then Pages else Copies.Choice_Vectors.Empty_Vector);

         --  The document to append, opened strictly from its real path.
         procedure Open_Other is
            Canonical : constant String :=
              (if Hostkit.Fs.Is_Link (Other) then "" else Hostkit.Fs.Canonical_Path (Other));
            Result : Pdflib.Status := Pdflib.IO_Error;
         begin
            if Canonical /= "" then
               Extra.Acquire (Canonical, Result);
            end if;
            if Result = Pdflib.Success then
               Extra_Library.Create (Result => Result);
            end if;
            if Result = Pdflib.Success then
               Appended.Open_Source (Extra'Unchecked_Access, Extra_Library, Result, Repair => False);
            end if;
            Check :=
              (if Result in Pdflib.Invalid_Document | Pdflib.Unsupported_Feature | Pdflib.Encrypted_Document
                  | Pdflib.Password_Required then Local.Refused
               elsif Result /= Pdflib.Success then Local.Failed
               else Local.Ready);
         end Open_Other;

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
            Copies.Write (Doc, (if Other = "" then Doc else Appended), Chosen, Emit'Access, Written);
            Ok := Written = Pdflib.Success;
         end Fill;
         --  Every page of the source, then every page of the document to append.
         procedure Choose_All is
         begin
            for P in 1 .. Pdflib.Pages.Count (Doc) loop
               Chosen.Append (Copies.Page_Choice'(Source => 1, Page => P));
            end loop;
            for P in 1 .. Pdflib.Pages.Count (Appended) loop
               Chosen.Append (Copies.Page_Choice'(Source => 2, Page => P));
            end loop;
         end Choose_All;
      begin
         Viewer_Copies.Open (Source, Value.Digest, Input, Library, Doc, Check);
         if Check = Local.Ready and then Other /= "" then
            Open_Other;
            if Check = Local.Ready then
               Choose_All;
            end if;
         end if;
         if Check /= Local.Ready then
            return Check;
         elsif Viewer_Files.Write_Parts (Path, Present and then Replace, Fill'Access) then
            return Local.Ready;
         end if;
         return (if Written in Pdflib.Unsupported_Feature | Pdflib.Invalid_Argument | Pdflib.Resource_Limit_Exceeded
                 then Local.Refused else Local.Failed);
      end;
   end Save;

end Viewer_Page_Copies;
