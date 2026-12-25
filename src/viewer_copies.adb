with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with Hostkit.Fs;
with Pdflib.Contexts;
with Pdflib.Documents;
with Viewer_Highlights;
with Viewer_Sessions;
with Viewer_Sources;

package body Viewer_Copies is

   package Copies renames Pdflib.Annotation_Copies;
   package Local renames Viewer_State;
   use Ada.Strings.Unbounded;
   use type Pdflib.Status;
   use type Local.Outcome;
   use type Local.Mark_Kind;

   function Colour_Of (Slot : Viewer_Highlights.Ink) return Copies.Colour is
     (Long_Float (Viewer_Highlights.Palette (Slot) (1)) / 255.0,
      Long_Float (Viewer_Highlights.Palette (Slot) (2)) / 255.0,
      Long_Float (Viewer_Highlights.Palette (Slot) (3)) / 255.0);

   --  "YYYY-MM-DD HH:MM:SS" as 14 digits, or spaces when it is not that.
   function Digits_Of (Stamp : String) return String is
      Positions : constant array (1 .. 14) of Positive := [1, 2, 3, 4, 6, 7, 9, 10, 12, 13, 15, 16, 18, 19];
      Result : String (1 .. 14);
   begin
      for I in Positions'Range loop
         Result (I) := Stamp (Stamp'First + Positions (I) - 1);
         if Result (I) not in '0' .. '9' then
            return [1 .. 14 => ' '];
         end if;
      end loop;
      return Result;
   end Digits_Of;

   function Markups (Value : Viewer_State.Snapshot) return Copies.Markup_Vectors.Vector is
      Result : Copies.Markup_Vectors.Vector;
   begin
      for M of Value.Entries loop
         declare
            Item : Copies.Markup :=
              (Kind => Copies.Note, Page => M.Page, Anchor => M.Anchor, Colour => Colour_Of (M.Color),
               Contents => M.Body_Text, Name => To_Unbounded_String (Ada.Strings.Fixed.Trim (M.Id, Ada.Strings.Both)),
               Modified => Digits_Of (M.Modified), others => <>);
         begin
            if M.Kind = Local.Note then
               Result.Append (Item);
            elsif M.Kind = Local.Highlight and then not M.Boxes.Is_Empty then
               Item.Kind := Copies.Highlight;
               --  One annotation for each run of boxes on the same page.
               for B of M.Boxes loop
                  if not Item.Quads.Is_Empty and then B.Page /= Item.Page then
                     Result.Append (Item);
                     Item.Quads.Clear;
                  end if;
                  Item.Page := B.Page;
                  Item.Quads.Append (Copies.Quad'(for K in 1 .. 4 => B.Box (K)));
               end loop;
               Result.Append (Item);
            end if;
         end;
      end loop;
      return Result;
   end Markups;

   --  Open Source as pdflib reads it and check that it is still the file the state belongs to.
   procedure Open
     (Source : String; Digest : Viewer_Sessions.Fingerprint; Input : aliased in out Viewer_Sources.File;
      Library : in out Pdflib.Contexts.Context; Doc : in out Pdflib.Documents.Document;
      Outcome : out Local.Outcome)
   is
      Canonical : constant String := (if Hostkit.Fs.Is_Link (Source) then "" else Hostkit.Fs.Canonical_Path (Source));
      Hash : Pdflib.Documents.Source_Digest;
      Hex : constant String := "0123456789abcdef";
      Result : Pdflib.Status := Pdflib.IO_Error;
   begin
      if Canonical /= "" then
         Input.Acquire (Canonical, Result);
      end if;
      if Result = Pdflib.Success then
         Library.Create (Result => Result);
      end if;
      if Result = Pdflib.Success then
         Doc.Open_Source (Input'Unchecked_Access, Library, Result, Repair => False);
      end if;
      if Result = Pdflib.Success then
         Doc.Fingerprint (Hash, Result);
      end if;
      Outcome :=
        (if Result in Pdflib.Invalid_Document | Pdflib.Unsupported_Feature | Pdflib.Encrypted_Document
            | Pdflib.Password_Required then Local.Refused
         elsif Result /= Pdflib.Success then Local.Failed
         elsif (for some I in Hash'Range =>
                  Digest (2 * I - 1 .. 2 * I)
                  /= Hex (1 + Natural (Hash (I)) / 16) & Hex (1 + Natural (Hash (I)) mod 16))
         then Local.Refused
         else Local.Ready);
   end Open;

   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String;
      Replace, Permitted : Boolean) return Viewer_State.Outcome
   is
      Items : constant Copies.Markup_Vectors.Vector := Markups (Value);
      Check : Local.Outcome;
   begin
      if not Permitted or else Value.Encrypted or else Items.Is_Empty then
         return Local.Refused;
      end if;
      Check := Local.Target (Store, Source, Path, "pdf", Replace);
      if Check /= Local.Ready then
         return Check;
      end if;
      declare
         Input : aliased Viewer_Sources.File;
         Library : Pdflib.Contexts.Context;
         Doc : Pdflib.Documents.Document;
         Written : Pdflib.Status := Pdflib.Success;
         Present : constant Boolean := not Hostkit.Fs.Entry_Is_Absent (Path);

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
            Copies.Write (Doc, Items, Emit'Access, Written);
            Ok := Written = Pdflib.Success;
         end Fill;
      begin
         Open (Source, Value.Digest, Input, Library, Doc, Check);
         if Check /= Local.Ready then
            return Check;
         elsif Viewer_Files.Write_Parts (Path, Present and then Replace, Fill'Access) then
            return Local.Ready;
         end if;
         return (if Written in Pdflib.Unsupported_Feature | Pdflib.Invalid_Argument then Local.Refused
                 else Local.Failed);
      end;
   end Save;

end Viewer_Copies;
