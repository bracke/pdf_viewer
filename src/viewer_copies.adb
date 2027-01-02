with Ada.Directories;
with Viewer_Stamp_Text;
with Pdflib.Geometry;
with Ada.Streams;
with CryptoLib.Errors;
with CryptoLib.Random;
with CryptoLib.Secure_Wipe;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with Hostkit.Fs;
with Hostkit.Resources;
with Hostkit.Metadata;
with Viewer_Highlights;

package body Viewer_Copies is
   --  The texts named Approved, shared with the threads that make copies.
   protected Approved is
      procedure Set (Texts : Text_Sets.Set);
      function Contains (Text : String) return Boolean;
   private
      Known : Text_Sets.Set;
   end Approved;

   protected body Approved is
      procedure Set (Texts : Text_Sets.Set) is
      begin
         Known := Texts;
      end Set;

      function Contains (Text : String) return Boolean is (Known.Contains (Text));
   end Approved;

   procedure Name_Approved (Texts : Text_Sets.Set) is
   begin
      Approved.Set (Texts);
   end Name_Approved;

   package Copies renames Pdflib.Annotation_Copies;
   package Local renames Viewer_State;
   use Ada.Strings.Unbounded;
   use type Pdflib.Status;
   use type Local.Outcome;
   use type Local.Mark_Kind;
   use type Hostkit.Fs.Entry_Kind;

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

   --  The size of text box text, in points.
   Text_Size : constant := 12.0;

   function Corners (S : Local.Point_Lists.Vector) return Pdflib.Geometry.Rectangle is
     ((Long_Float'Min (S (1).X, S (2).X), Long_Float'Min (S (1).Y, S (2).Y)),
      (Long_Float'Max (S (1).X, S (2).X), Long_Float'Max (S (1).Y, S (2).Y)));

   --  A drawing as an ink, square, circle or free text annotation.
   procedure Add_Drawing (M : Local.Mark; Item : in out Copies.Markup; Result : in out Copies.Markup_Vectors.Vector)
   is
   begin
      Item.Kind := (case Local.Drawing_Kind (M.Kind) is
                       when Local.Freehand_Kind => Copies.Ink, when Local.Rectangle => Copies.Square,
                       when Local.Ellipse => Copies.Circle, when Local.Text_Box => Copies.Free_Text,
                       when Local.Line | Local.Arrow => Copies.Line, when Local.Polygon => Copies.Polygon,
                       when Local.Stamp | Local.Picture => Copies.Stamp);
      Item.Line_Width := Long_Float (M.Width);
      if M.Kind = Local.Stamp and then Approved.Contains (To_String (M.Body_Text)) then
         Item.Stamp_Name := To_Unbounded_String ("Approved");
      end if;
      if M.Kind = Local.Picture then
         --  Read here, on the writer's task; a picture gone or grown too large stops the copy.
         begin
            Item.Picture := Viewer_Files.Read (To_String (M.Body_Text), Copies.Max_Stamp_Picture_Bytes);
         exception
            when Viewer_Files.File_Error => raise Picture_Missing;  --  AQ: reported as the signature missing.
         end;
         Item.Contents := (if Length (M.Label) > 0 then M.Label
                           else To_Unbounded_String (Ada.Directories.Simple_Name (To_String (M.Body_Text))));
         Item.Opacity := Long_Float (M.Opacity) / 100.0;
         Item.Line_Width := 1.0;
      end if;
      Item.Marker := M.Kind = Local.Highlighter;
      Item.Font_Size := Text_Size;
      if M.Kind in Local.Freehand_Kind | Local.Polygon then
         for S of M.Strokes loop
            declare
               Line : Copies.Point_Vectors.Vector;
            begin
               for P of S loop
                  Line.Append (P);
               end loop;
               Item.Strokes.Append (Line);
            end;
         end loop;
      elsif M.Kind in Local.Line | Local.Arrow then
         Item.Anchor := M.Strokes (1) (1);
         Item.Line_End := M.Strokes (1) (2);
         Item.Arrow := M.Kind = Local.Arrow;
      else
         Item.Box := Corners (M.Strokes (1));
      end if;
      Result.Append (Item);
   end Add_Drawing;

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
               --  A reply answers the note made from its mark, or the document's annotation unless it is removed.
               if M.Reply_To /= [1 .. 32 => ' '] then
                  for K in 1 .. Result.Last_Index loop
                     if Copies."=" (Result (K).Kind, Copies.Note) and then Result (K).Page = M.Page
                       and then To_String (Result (K).Name) = Ada.Strings.Fixed.Trim (M.Reply_To, Ada.Strings.Both)
                     then
                        Item.Reply_To := K;
                     end if;
                  end loop;
               elsif M.Reply_To_Annotation > 0
                 and then not (Local.Change_Index (Value, M.Page, M.Reply_To_Annotation) > 0
                               and then Value.Changes (Local.Change_Index (Value, M.Page, M.Reply_To_Annotation))
                                          .Removed)
               then
                  Item.Reply_To_Annotation := M.Reply_To_Annotation;
               end if;
               Item.Icon := M.Icon;
               --  A status goes with the reply that carries it, and is left out with it.
               if Item.Reply_To > 0 or else Item.Reply_To_Annotation > 0 then
                  Item.State := M.State;
               end if;
               Result.Append (Item);
            elsif M.Kind in Local.Drawing_Kind and then not M.Strokes.Is_Empty then
               Add_Drawing (M, Item, Result);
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

   --  The changes to the document's own annotations as pdflib edits.
   function Edits (Value : Viewer_State.Snapshot) return Copies.Edit_Vectors.Vector is
      Result : Copies.Edit_Vectors.Vector;
   begin
      for C of Value.Changes loop
         Result.Append
           (Copies.Annotation_Edit'
              (Page => C.Page, Position => C.Position, Contents => C.Body_Text,
               Action => (if C.Removed then Copies.Remove elsif C.Retexted then Copies.Replace_Contents
                          else Copies.Keep_Contents),
               Reframe => C.Moved, Frame => C.Frame, Recolour => C.Recoloured, Colour => Colour_Of (C.Color),
               Retarget => C.Retargeted, Target_Page => C.Target_Page, URI => C.URI));
      end loop;
      return Result;
   end Edits;

   protected body Key_Holder is
      procedure Hold (From : in out Viewer_Sessions.Secret) is
      begin
         Viewer_Sessions.Move (From, Key);
         Held := True;
      end Hold;
      procedure Take (Into : in out Viewer_Sessions.Secret; Found : out Boolean) is
      begin
         Found := Held;
         if Held then
            Viewer_Sessions.Move (Key, Into);
            Held := False;
         end if;
      end Take;
      procedure Drop is
      begin
         Viewer_Sessions.Clear (Key);
         Held := False;
      end Drop;
      function Is_Held return Boolean is (Held);
   end Key_Holder;

   function May (Doc : Pdflib.Documents.Document; Kind : Change) return Boolean is
     (May (Pdflib.Security.Info (Doc), Kind));

   function May (Info : Pdflib.Security.Security_Info; Kind : Change) return Boolean is
      Can : Pdflib.Security.Permissions renames Info.Allowed;
   begin
      return not Info.Encrypted or else Info.Owner_Access
        or else (case Kind is
                    when Nothing => True,
                    when Assemble => Can.Assemble or else Can.Modify,
                    when Modify => Can.Modify,
                    when Fill_Forms => Can.Fill_Forms or else Can.Annotate,
                    when Protection => False);
   end May;

   --  The protection a copy of Doc, opened with Password, keeps; False when no random bytes could be had.
   function Keep (Doc : Pdflib.Documents.Document; Password : String; Lock : in out Pdflib.Security.Protection)
      return Boolean
   is
      use type CryptoLib.Errors.Status;
      Info : constant Pdflib.Security.Security_Info := Pdflib.Security.Info (Doc);
      Hex : constant String := "0123456789abcdef";
      Rng : CryptoLib.Random.Random_Source;
      Raw : Ada.Streams.Stream_Element_Array (1 .. 16);
      Owner : String (1 .. 32);
      Drawn : CryptoLib.Errors.Status;
   begin
      Pdflib.Security.Clear (Lock);
      if not Info.Encrypted or else (Info.Owner_Access and then Password = "") then
         return True;
      elsif Info.Owner_Access then
         Pdflib.Security.Protect (Lock, Password, Password, Info.Allowed);
         return True;
      end if;
      CryptoLib.Random.Initialize_Production (Rng);
      Drawn := CryptoLib.Random.Fill (Rng, Raw);
      if Drawn = CryptoLib.Errors.Ok then
         for I in Raw'Range loop
            Owner (2 * Natural (I) - 1) := Hex (1 + Natural (Raw (I)) / 16);
            Owner (2 * Natural (I)) := Hex (1 + Natural (Raw (I)) mod 16);
         end loop;
         Pdflib.Security.Protect (Lock, Password, Owner, Info.Allowed);
      end if;
      CryptoLib.Secure_Wipe.Wipe (Raw'Address, Raw'Length);
      CryptoLib.Secure_Wipe.Wipe (Owner'Address, Owner'Length);
      return Drawn = CryptoLib.Errors.Ok;
   end Keep;

   function Standard_Fonts return String is
      Folder : constant String := "share/fonts/urw-base35";
      Beside : constant String := Hostkit.Resources.Beside_Executable (Folder);
      function Here (Path : String) return Boolean is
        (Hostkit.Fs."=" (Hostkit.Fs.Kind_Of (Path), Hostkit.Fs.Directory_Entry));
   begin
      return (if Here (Beside) then Beside elsif Here (Folder) then Folder
              elsif Here ("../" & Folder) then "../" & Folder else "");
   end Standard_Fonts;

   procedure Open
     (Source : String; Digest : Viewer_Sessions.Fingerprint; Input : aliased in out Viewer_Sources.File;
      Library : in out Pdflib.Contexts.Context; Doc : in out Pdflib.Documents.Document;
      Outcome : out Local.Outcome; Repair : Boolean := False; Unlock : Boolean := False;
      Key : access constant Viewer_Sessions.Secret := null; Lock : access Pdflib.Security.Protection := null)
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
         if Unlock then
            declare
               Held : Viewer_Sessions.Secret;
               Found : Boolean := False;
               procedure Open_With (Password : String) is
               begin
                  Doc.Open_Source (Input'Unchecked_Access, Library, Result, Password => Password, Repair => Repair);
                  if Result = Pdflib.Success and then Lock /= null and then not Keep (Doc, Password, Lock.all) then
                     Result := Pdflib.IO_Error;
                  end if;
               end Open_With;
            begin
               if Key /= null then
                  Viewer_Sessions.Use_Text (Key.all, Open_With'Access);
               else
                  Save_Key.Take (Held, Found);
                  if Found then
                     Viewer_Sessions.Use_Text (Held, Open_With'Access);
                  else
                     Open_With ("");
                  end if;
               end if;
            end;
         else
            Doc.Open_Source (Input'Unchecked_Access, Library, Result, Repair => Repair);
         end if;
      end if;
      if Result = Pdflib.Success then
         Doc.Fingerprint (Hash, Result);
      end if;
      if Result = Pdflib.Success and then Standard_Fonts /= "" then
         declare
            Fonts : Pdflib.Status;
         begin
            --  Without them text in a base font is left out; the document is still usable.
            Doc.Set_Standard_Font_Directory (Standard_Fonts, Fonts);
         end;
      end if;
      Outcome :=
        (if Unlock and then Result = Pdflib.Password_Required then Local.Needs_Password
         elsif Result in Pdflib.Invalid_Document | Pdflib.Unsupported_Feature | Pdflib.Encrypted_Document
            | Pdflib.Password_Required then Local.Refused
         elsif Result /= Pdflib.Success then Local.Failed
         elsif (for some I in Hash'Range =>
                  Digest (2 * I - 1 .. 2 * I)
                  /= Hex (1 + Natural (Hash (I)) / 16) & Hex (1 + Natural (Hash (I)) mod 16))
         then Local.Refused
         else Local.Ready);
   end Open;

   function Has_Marks (Value : Local.Snapshot; Fills : Copies.Fill_Vectors.Vector) return Boolean is
     (not Markups (Value).Is_Empty or else not Fills.Is_Empty or else not Edits (Value).Is_Empty);

   function Write_Copy
     (Value : Local.Snapshot; Source, Path : String; Fills : Copies.Fill_Vectors.Vector;
      Key : access constant Viewer_Sessions.Secret := null; Marks : Boolean := True;
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices) return Local.Outcome
   is
      Items : constant Copies.Markup_Vectors.Vector :=
        (if Marks then Markups (Value) else Copies.Markup_Vectors.Empty_Vector);
      Changes : constant Copies.Edit_Vectors.Vector :=
        (if Marks then Edits (Value) else Copies.Edit_Vectors.Empty_Vector);
      Values : constant Copies.Fill_Vectors.Vector := (if Marks then Fills else Copies.Fill_Vectors.Empty_Vector);
      Input : aliased Viewer_Sources.File;
      Library : Pdflib.Contexts.Context;
      Doc : Pdflib.Documents.Document;
      Written : Pdflib.Status := Pdflib.Success;
      Check : Local.Outcome;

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
         Copies.Write (Doc, Items, Values, Changes, Emit'Access, Written,
                       Font => Viewer_Stamp_Text.Appearance (Items, Values, Viewer_Stamp_Text.Default_Fonts),
                       Layers => Layers);
         Ok := Written = Pdflib.Success;
      end Fill;
   begin
      Open (Source, Value.Digest, Input, Library, Doc, Check, Repair => Value.Repair, Unlock => True, Key => Key);
      if Check /= Local.Ready then
         return Check;
      elsif Viewer_Files.Write_Parts (Path, not Hostkit.Fs.Entry_Is_Absent (Path), Fill'Access) then
         return Local.Ready;
      end if;
      return (if Written in Pdflib.Unsupported_Feature | Pdflib.Invalid_Argument then Local.Refused else Local.Failed);
   end Write_Copy;

   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String;
      Replace, Permitted : Boolean;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector := Pdflib.Annotation_Copies.Fill_Vectors.Empty_Vector)
      return Viewer_State.Outcome
   is
      Items : constant Copies.Markup_Vectors.Vector := Markups (Value);
      Changes : constant Copies.Edit_Vectors.Vector := Edits (Value);
      Check : Local.Outcome;
   begin
      if not Permitted or else (Items.Is_Empty and then Fills.Is_Empty and then Changes.Is_Empty) then
         return Local.Refused;
      end if;
      Check := Local.Target (Store, Source, Path, "pdf", Replace);
      if Check /= Local.Ready then
         return Check;
      end if;
      return Write_Copy (Value, Source, Path, Fills);
   end Save;

   function Save_In_Place
     (Value : Viewer_State.Snapshot; Source : String; Permitted : Boolean;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector) return Viewer_State.Outcome
   is
      Items : constant Copies.Markup_Vectors.Vector := Markups (Value);
      Changes : constant Copies.Edit_Vectors.Vector := Edits (Value);
      Known : Boolean := False;
      Mode : Natural := 0;
      Check : Local.Outcome;
   begin
      if not Permitted or else (Items.Is_Empty and then Fills.Is_Empty and then Changes.Is_Empty)
        or else Hostkit.Fs.Is_Link (Source) or else Hostkit.Fs.Kind_Of (Source) /= Hostkit.Fs.Ordinary_File_Entry
      then
         return Local.Refused;
      end if;
      Mode := Hostkit.Metadata.File_Permission_Bits (Source, Known);
      if not Known then
         return Local.Refused;
      end if;
      declare
         Input : aliased Viewer_Sources.File;
         Library : Pdflib.Contexts.Context;
         Doc : Pdflib.Documents.Document;
         Written : Pdflib.Status := Pdflib.Success;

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
            Copies.Write (Doc, Items, Fills, Changes, Emit'Access, Written,
                          Font => Viewer_Stamp_Text.Appearance (Items, Fills, Viewer_Stamp_Text.Default_Fonts));
            Ok := Written = Pdflib.Success;
         end Fill;
      begin
         Open (Source, Value.Digest, Input, Library, Doc, Check, Repair => Value.Repair, Unlock => True);
         if Check /= Local.Ready then
            return Check;
         elsif Viewer_Files.Write_Parts (Source, True, Fill'Access, Mode => Mode) then
            return Local.Ready;
         end if;
         return (if Written in Pdflib.Unsupported_Feature | Pdflib.Invalid_Argument then Local.Refused
                 else Local.Failed);
      end;
   end Save_In_Place;

end Viewer_Copies;
