with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Hostkit.Resources;
with Ada.Strings.Unbounded;
with Ada.Strings.Wide_Wide_Unbounded;
with Guikit.Bidi;
with Textrender.Fonts;

package body Viewer_Stamp_Text is

   use Ada.Strings.Wide_Wide_Unbounded;
   use type Textrender.Fonts.Load_Result;

   --  The placeholders, as one superscript digit each while the text is laid out, so that their letters are
   --  neither reordered nor their braces mirrored, and each is placed as the number it becomes.
   type Placeholder is (Page, Pages, Bates);
   type Placeholder_List is array (Positive range <>) of Placeholder;
   --  {pages} before {page}, which begins it.
   Search_Order : constant Placeholder_List := [Pages, Page, Bates];
   Spelling : constant array (Placeholder) of Unbounded_Wide_Wide_String :=
     [To_Unbounded_Wide_Wide_String ("{page}"), To_Unbounded_Wide_Wide_String ("{pages}"),
      To_Unbounded_Wide_Wide_String ("{bates}")];
   function Mark (P : Placeholder) return Wide_Wide_Character is
     (Wide_Wide_Character'Val (16#2074# + Placeholder'Pos (P)));

   function Is_Latin (Text : Wide_Wide_String) return Boolean is
     (for all C of Text => Wide_Wide_Character'Pos (C) in 16#20# .. 16#7E# | 16#A0# .. 16#FF#);

   --  Text with each placeholder as its mark.
   function Marked (Text : Wide_Wide_String) return Wide_Wide_String is
      Done : Unbounded_Wide_Wide_String;
      I : Positive := Text'First;
      Found : Boolean;
   begin
      while I <= Text'Last loop
         Found := False;
         for P of Search_Order loop
            declare
               Word : constant Wide_Wide_String := To_Wide_Wide_String (Spelling (P));
            begin
               if not Found and then I + Word'Length - 1 <= Text'Last and then Text (I .. I + Word'Length - 1) = Word
               then
                  Append (Done, Mark (P));
                  I := I + Word'Length;
                  Found := True;
               end if;
            end;
         end loop;
         if not Found then
            Append (Done, Text (I));
            I := I + 1;
         end if;
      end loop;
      return To_Wide_Wide_String (Done);
   end Marked;

   function Display_Order
     (Text : Wide_Wide_String; Has_Glyph : access function (Codepoint : Natural) return Boolean := null)
      return Wide_Wide_String
   is
      function Any (Codepoint : Natural) return Boolean is
         pragma Unreferenced (Codepoint);
      begin
         return True;
      end Any;
      Input : constant String := Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Marked (Text));
      Line : constant Guikit.Bidi.Line :=
        Guikit.Bidi.Lay_Out (Input, (if Has_Glyph = null then Any'Access else Has_Glyph));
      Done : Unbounded_Wide_Wide_String;
   begin
      for C of Line.Clusters loop
         --  A space has no glyph: its own text.
         if C.Glyph_Count = 0 and then C.Length > 0 then
            Append (Done, Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Decode
                            (Input (Input'First + C.First .. Input'First + C.First + C.Length - 1)));
         end if;
         for G in C.Glyph_First .. C.Glyph_First + C.Glyph_Count - 1 loop
            declare
               Code : constant Natural := Line.Glyphs (G);
               Kept : Boolean := False;
            begin
               for P in Placeholder loop
                  if Code = Wide_Wide_Character'Pos (Mark (P)) then
                     Append (Done, Spelling (P));
                     Kept := True;
                  end if;
               end loop;
               if not Kept then
                  Append (Done, Wide_Wide_Character'Val (Code));
               end if;
            end;
         end loop;
      end loop;
      return To_Wide_Wide_String (Done);
   end Display_Order;

   function Stamp_Fonts (Bundled : String) return Font_Lists.Vector is
      Fonts : Font_Lists.Vector;
   begin
      Fonts.Append (Bundled);
      for Path of Font_Lists.Vector'
        ["/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf",
         "/usr/share/fonts/noto/NotoSansArabic-Regular.ttf",
         "/usr/share/fonts/google-noto/NotoSansArabic-Regular.ttf",
         "/usr/share/fonts/truetype/freefont/FreeSerif.ttf",
         "/usr/share/fonts/gnu-free/FreeSerif.ttf",
         "C:\Windows\Fonts\arial.ttf",
         "C:\Windows\Fonts\segoeui.ttf",
         "/System/Library/Fonts/Supplemental/Arial Unicode.ttf",
         "/Library/Fonts/Arial Unicode.ttf"]
      loop
         Fonts.Append (Path);
      end loop;
      return Fonts;
   end Stamp_Fonts;

   function Default_Fonts return Font_Lists.Vector is
      Fonts : Font_Lists.Vector := Stamp_Fonts (Hostkit.Resources.Beside_Executable ("share/fonts/DejaVuSans.ttf"));
   begin
      Fonts.Insert (2, "share/fonts/DejaVuSans.ttf");
      Fonts.Insert (3, "../share/fonts/DejaVuSans.ttf");
      return Fonts;
   end Default_Fonts;

   package Text_Lists is new Ada.Containers.Indefinite_Vectors (Positive, Wide_Wide_String);

   --  Whether Path is a TrueType font with a glyph for every character of Texts.
   function Draws_All (Path : String; Texts : Text_Lists.Vector) return Boolean is
      Face : Textrender.Fonts.Font;
      Fits : Boolean := False;
      function Has (C : Wide_Wide_Character) return Boolean is
        (Wide_Wide_Character'Pos (C) <= Textrender.Fonts.Codepoint'Last
         and then Textrender.Fonts.Has_Glyph (Face, Wide_Wide_Character'Pos (C)));
   begin
      if Textrender.Fonts.Load (Face, Path) = Textrender.Fonts.Loaded then
         Fits := (for all T of Texts => (for all C of T => C < ' ' or else Has (C)));
      end if;
      Textrender.Fonts.Reset (Face);
      return Fits;
   end Draws_All;

   --  Display_Order for pdflib, each line on its own.
   function Shown (Text : Wide_Wide_String) return Wide_Wide_String is (Display_Order (Text));

   function Appearance
     (Items : Pdflib.Annotation_Copies.Markup_Vectors.Vector; Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector;
      Fonts : Font_Lists.Vector) return Pdflib.Annotation_Copies.Appearance_Font
   is
      use type Pdflib.Annotation_Copies.Markup_Kind;
      Texts : Text_Lists.Vector;
      procedure Take (UTF_8 : String) is
      begin
         declare
            Text : constant Wide_Wide_String := Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Decode (UTF_8);
         begin
            if not Is_Latin ([for C of Text => (if C < ' ' then ' ' else C)]) then
               Texts.Append (Text);
               Texts.Append (Display_Order (Text));
            end if;
         end;
      exception
         when others =>
            --  Not UTF-8: pdflib refuses it.
            null;
      end Take;
   begin
      for M of Items loop
         if M.Kind in Pdflib.Annotation_Copies.Free_Text | Pdflib.Annotation_Copies.Stamp then
            Take (Ada.Strings.Unbounded.To_String (M.Contents));
         end if;
      end loop;
      for F of Fills loop
         Take (Ada.Strings.Unbounded.To_String (F.Value));
      end loop;
      if not Texts.Is_Empty then
         for Path of Fonts loop
            if Draws_All (Path, Texts) then
               return (Font_File => Ada.Strings.Unbounded.To_Unbounded_String (Path), Display => Shown'Access);
            end if;
         end loop;
      end if;
      return Pdflib.Annotation_Copies.No_Font;
   end Appearance;

   --  Whether Path is a TrueType font with a glyph for every character of the stamps' text and the digits.
   function Covers (Path : String; Stamp : Pdflib.Page_Copies.Stamping) return Boolean is
      Face : Textrender.Fonts.Font;
      Fits : Boolean := False;
      function Has (C : Wide_Wide_Character) return Boolean is
        (Wide_Wide_Character'Pos (C) <= Textrender.Fonts.Codepoint'Last
         and then Textrender.Fonts.Has_Glyph (Face, Wide_Wide_Character'Pos (C)));
   begin
      if Textrender.Fonts.Load (Face, Path) = Textrender.Fonts.Loaded then
         Fits := (for all D in Wide_Wide_Character'('0') .. '9' => Has (D))
           and then (for all S of Stamp.Stamps =>
                       (for all C of To_Wide_Wide_String (S.Text) => C in '{' | '}' or else Has (C)));
      end if;
      Textrender.Fonts.Reset (Face);
      return Fits;
   end Covers;

   function Prepared (Stamp : Pdflib.Page_Copies.Stamping; Fonts : Font_Lists.Vector)
     return Pdflib.Page_Copies.Stamping
   is
      Ready : Pdflib.Page_Copies.Stamping := Stamp;
      Chosen : Ada.Strings.Unbounded.Unbounded_String;
      Face : Textrender.Fonts.Font;
      Loaded : Boolean;
      function Has (Codepoint : Natural) return Boolean is
        (Loaded and then Codepoint <= Textrender.Fonts.Codepoint'Last
         and then Textrender.Fonts.Has_Glyph (Face, Codepoint));
   begin
      if Fonts.Is_Empty or else (for all S of Stamp.Stamps => Is_Latin (To_Wide_Wide_String (S.Text))) then
         return Stamp;
      end if;
      Chosen := Ada.Strings.Unbounded.To_Unbounded_String (Fonts.First_Element);
      for Path of Fonts loop
         if Covers (Path, Stamp) then
            Chosen := Ada.Strings.Unbounded.To_Unbounded_String (Path);
            exit;
         end if;
      end loop;
      Loaded := Textrender.Fonts.Load (Face, Ada.Strings.Unbounded.To_String (Chosen)) = Textrender.Fonts.Loaded;
      for S of Ready.Stamps loop
         S.Text := To_Unbounded_Wide_Wide_String (Display_Order (To_Wide_Wide_String (S.Text), Has'Access));
      end loop;
      Textrender.Fonts.Reset (Face);
      Ready.Font_File := Chosen;
      return Ready;
   end Prepared;

end Viewer_Stamp_Text;
