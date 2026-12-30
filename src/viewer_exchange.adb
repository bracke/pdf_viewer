with Ada.Directories;
with Ada.Strings.Unbounded;
with Ada.Characters.Handling;
with Hostkit.Fs;
with Pdflib.Annotation_Copies;
with Pdflib.Annotation_Exchange;
with Pdflib.Contexts;
with Pdflib.Documents;
with Pdflib.Geometry;
with Viewer_Copies;
with Viewer_Highlights;
with Viewer_Sources;
with Viewer_Text;

package body Viewer_Exchange is

   use Ada.Strings.Unbounded;
   package Local renames Viewer_State;
   package Copies renames Pdflib.Annotation_Copies;
   package Exchange renames Pdflib.Annotation_Exchange;
   use type Pdflib.Status;
   use type Local.Outcome;
   use type Copies.Markup_Kind;
   use type Exchange.Format;
   use type Hostkit.Fs.Entry_Kind;
   use type Ada.Directories.File_Size;

   function Ends_With (Path, Ending : String) return Boolean is
     (Path'Length > Ending'Length
      and then Ada.Characters.Handling.To_Lower (Path (Path'Last - Ending'Length + 1 .. Path'Last)) = Ending);

   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String; Replace : Boolean)
      return Viewer_State.Outcome
   is
      Kind : constant Exchange.Format := (if Ends_With (Path, ".fdf") then Exchange.FDF else Exchange.XFDF);
      Marks : constant Copies.Markup_Vectors.Vector := Viewer_Copies.Markups (Value);
      Items : Copies.Markup_Vectors.Vector;
      Check : Local.Outcome :=
        Local.Target (Store, Source, Path, (if Kind = Exchange.FDF then "fdf" else "xfdf"), Replace);
      Present : constant Boolean := not Hostkit.Fs.Entry_Is_Absent (Path);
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
         Exchange.Write (Doc, Items, Kind, Ada.Directories.Simple_Name (Source), Emit'Access, Written);
         Ok := Written = Pdflib.Success;
      end Fill;
   begin
      if Check /= Local.Ready then
         return Check;
      end if;
      Viewer_Copies.Open (Source, Value.Digest, Input, Library, Doc, Check, Repair => Value.Repair, Unlock => True);
      if Check /= Local.Ready then
         return Check;
      end if;
      --  The document's own annotations as the tab changed them, then the marks.
      declare
         Left_Out : Natural;
      begin
         Exchange.Document_Markups (Doc, Viewer_Copies.Edits (Value), Items, Left_Out, Written);
      end;
      if Written /= Pdflib.Success then
         return (if Written in Pdflib.Invalid_Document | Pdflib.Resource_Limit_Exceeded then Local.Refused
                 else Local.Failed);
      end if;
      for M of Marks loop
         exit when Natural (Items.Length) >= Copies.Max_Markups;
         Items.Append (M);
      end loop;
      if Items.Is_Empty then
         return Local.Refused;
      elsif Viewer_Files.Write_Parts (Path, Present and then Replace, Fill'Access) then
         return Local.Ready;
      end if;
      return (if Written in Pdflib.Invalid_Argument | Pdflib.Resource_Limit_Exceeded then Local.Refused
              else Local.Failed);
   end Save;

   --  The palette slot nearest a colour.
   function Slot_Of (C : Copies.Colour) return Viewer_Highlights.Ink is
      Best : Viewer_Highlights.Ink := 0;
      Least : Long_Float := Long_Float'Last;
   begin
      for Slot in Viewer_Highlights.Ink loop
         declare
            P : Viewer_Highlights.RGB renames Viewer_Highlights.Palette (Slot);
            Distance : constant Long_Float :=
              (C.Red * 255.0 - Long_Float (P (1))) ** 2 + (C.Green * 255.0 - Long_Float (P (2))) ** 2
              + (C.Blue * 255.0 - Long_Float (P (3))) ** 2;
         begin
            if Distance < Least then
               Least := Distance;
               Best := Slot;
            end if;
         end;
      end loop;
      return Best;
   end Slot_Of;

   function Points (Line : Copies.Point_Vectors.Vector) return Local.Point_Lists.Vector is
      Result : Local.Point_Lists.Vector;
   begin
      for P of Line loop
         Result.Append (P);
      end loop;
      return Result;
   end Points;

   function Two (A, B : Pdflib.Geometry.Point) return Local.Stroke_Lists.Vector is
      Pair : Local.Point_Lists.Vector;
   begin
      Pair.Append (A);
      Pair.Append (B);
      return Local.Stroke_Lists.To_Vector (Pair, 1);
   end Two;

   --  An annotation as the mark the viewer would have drawn for it.
   function Mark_Of (Item : Copies.Markup) return Local.Mark is
      M : Local.Mark :=
        (Page => Item.Page, Anchor => Item.Anchor, Body_Text => Item.Contents, Color => Slot_Of (Item.Colour),
         Width => Natural'Max (1, Natural'Min (12, Natural (Long_Float'Rounding (Item.Line_Width)))),
         others => <>);
   begin
      case Item.Kind is
         when Copies.Highlight =>
            M.Kind := Local.Highlight;
            for Q of Item.Quads loop
               M.Boxes.Append (Viewer_Text.Region'(Page => Item.Page, Box => [for K in 1 .. 4 => Q (K)]));
            end loop;
            if not Item.Quads.Is_Empty then
               M.Anchor := Item.Quads.First_Element (1);
            end if;
         when Copies.Note =>
            M.Kind := Local.Note;
         when Copies.Ink | Copies.Polygon =>
            M.Kind := (if Item.Kind = Copies.Polygon then Local.Polygon
                       elsif Item.Marker then Local.Highlighter else Local.Ink);
            for S of Item.Strokes loop
               M.Strokes.Append (Points (S));
            end loop;
         when Copies.Square | Copies.Circle | Copies.Free_Text | Copies.Stamp =>
            M.Kind := (case Item.Kind is
                          when Copies.Square => Local.Rectangle, when Copies.Circle => Local.Ellipse,
                          when Copies.Free_Text => Local.Text_Box, when others => Local.Stamp);
            M.Strokes := Two (Item.Box.Lower_Left, Item.Box.Upper_Right);
            if Item.Kind = Copies.Stamp and then Length (M.Body_Text) = 0 then
               M.Body_Text := Item.Stamp_Name;
            end if;
         when Copies.Line =>
            M.Kind := (if Item.Arrow then Local.Arrow else Local.Line);
            M.Strokes := Two (Item.Anchor, Item.Line_End);
      end case;
      if M.Kind in Local.Drawing_Kind and then not M.Strokes.Is_Empty and then not M.Strokes (1).Is_Empty then
         M.Anchor := M.Strokes (1) (1);
      end if;
      return M;
   end Mark_Of;

   function Load
     (Value : Viewer_State.Snapshot; Source, Path : String; Found : out Viewer_State.Marks.Vector;
      Skipped : out Natural) return Viewer_State.Outcome
   is
      Check : Local.Outcome;
      Input : aliased Viewer_Sources.File;
      Library : Pdflib.Contexts.Context;
      Doc : Pdflib.Documents.Document;
      Data : Unbounded_String;
      Read : Pdflib.Status;
      Items : Copies.Markup_Vectors.Vector;
   begin
      Found.Clear;
      Skipped := 0;
      if Path'Length = 0 or else Hostkit.Fs.Is_Link (Path)
        or else Hostkit.Fs.Kind_Of (Path) /= Hostkit.Fs.Ordinary_File_Entry
        or else Hostkit.Fs.Size_Of (Path) > Largest_File
      then
         return Local.Refused;
      end if;
      Data := Viewer_Files.Read (Path, Largest_File);
      Viewer_Copies.Open (Source, Value.Digest, Input, Library, Doc, Check, Repair => Value.Repair, Unlock => True);
      if Check /= Local.Ready then
         return Check;
      end if;
      declare
         Text : constant String := To_String (Data);
      begin
         Exchange.Read (Doc, [for C of Text => Character'Pos (C)], Items, Skipped, Read);
      end;
      if Read /= Pdflib.Success then
         return (if Read in Pdflib.Invalid_Document | Pdflib.Unsupported_Feature | Pdflib.Resource_Limit_Exceeded
                 then Local.Refused else Local.Failed);
      end if;
      for Item of Items loop
         Found.Append (Mark_Of (Item));
      end loop;
      return Local.Ready;
   exception
      --  AQ: audited exception boundary. A file that cannot be read is refused, as any unusable one is.
      when Viewer_Files.File_Error | Ada.Directories.Name_Error | Ada.Directories.Use_Error =>
         return Local.Refused;
   end Load;

end Viewer_Exchange;
