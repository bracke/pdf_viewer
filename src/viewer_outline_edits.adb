with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Ada.Strings.Wide_Wide_Unbounded;
with Pdflib.Navigation;

package body Viewer_Outline_Edits is

   use Ada.Strings.Unbounded;
   use type Viewer_Details.Kind;
   use type Pdflib.Navigation.Target_Kind;
   use type Pdflib.Page_Copies.Source_Number;
   package UTF renames Ada.Strings.UTF_Encoding.Wide_Wide_Strings;

   function From_Rows (Rows : Viewer_Details.Rows.Vector) return Item_Vectors.Vector is
      Result : Item_Vectors.Vector;
   begin
      for R of Rows loop
         exit when Natural (Result.Length) >= Max_Entries;
         if R.Category = Viewer_Details.Outline then
            Result.Append
              (Item'(Title => R.Caption,
                Level => Positive'Min (R.Level, (if Result.Is_Empty then 1 else Result.Last_Element.Level + 1)),
                Page => (if R.Target.Kind = Pdflib.Navigation.Internal_Destination and then R.Target.Destination.Valid
                         then R.Target.Destination.Page else 0)));
         end if;
      end loop;
      return Result;
   end From_Rows;

   function Count (Rows : Viewer_Details.Rows.Vector) return Natural is
      Total : Natural := 0;
   begin
      for R of Rows loop
         if R.Category = Viewer_Details.Outline then
            Total := Total + 1;
         end if;
      end loop;
      return Total;
   end Count;

   function Add (List : in out Item_Vectors.Vector; After : Natural; Title : String; Page : Positive)
                 return Natural
   is
      Place : Positive := List.Last_Index + 1;
      Level : Positive := 1;
   begin
      if Title = "" or else Natural (List.Length) >= Max_Entries then
         return 0;
      elsif After in 1 .. List.Last_Index then
         Level := List (After).Level;
         Place := After + 1;
         while Place <= List.Last_Index and then List (Place).Level > Level loop
            Place := Place + 1;
         end loop;
      end if;
      List.Insert (Place, Item'(To_Unbounded_String (Title), Level, Page));
      return Place;
   end Add;

   procedure Rename (List : in out Item_Vectors.Vector; Index : Positive; Title : String) is
   begin
      if Title /= "" then
         List (Index).Title := To_Unbounded_String (Title);
      end if;
   end Rename;

   procedure Remove (List : in out Item_Vectors.Vector; Index : Positive) is
      Level : constant Positive := List (Index).Level;
      Last : Positive := Index;
   begin
      while Last < List.Last_Index and then List (Last + 1).Level > Level loop
         Last := Last + 1;
      end loop;
      List.Delete (Index, Ada.Containers.Count_Type (Last - Index + 1));
   end Remove;

   procedure Show (List : Item_Vectors.Vector; Rows : in out Viewer_Details.Rows.Vector) is
      Kept : Viewer_Details.Rows.Vector;
      Place : Natural := 0;
   begin
      for R of Rows loop
         if R.Category = Viewer_Details.Outline then
            if Place = 0 then
               Place := Natural (Kept.Length) + 1;
            end if;
         else
            Kept.Append (R);
         end if;
      end loop;
      if Place = 0 then
         Place := Natural (Kept.Length) + 1;
      end if;
      for I in reverse 1 .. List.Last_Index loop
         declare
            Row : Viewer_Details.Row;
         begin
            Row.Category := Viewer_Details.Outline;
            Row.Caption := List (I).Title;
            Row.Level := List (I).Level;
            if List (I).Page > 0 then
               Row.Target.Kind := Pdflib.Navigation.Internal_Destination;
               Row.Target.Destination.Valid := True;
               Row.Target.Destination.Page := List (I).Page;
            end if;
            Kept.Insert (Place, Row);
         end;
      end loop;
      Rows := Kept;
   end Show;

   function For_Copy (List : Item_Vectors.Vector; Pages : Pdflib.Page_Copies.Choice_Vectors.Vector)
                      return Pdflib.Page_Copies.Outline_Vectors.Vector
   is
      Result : Pdflib.Page_Copies.Outline_Vectors.Vector;
      function Position (Page : Natural) return Natural is
      begin
         for I in 1 .. Pages.Last_Index loop
            if Page > 0 and then not Pages (I).Blank and then Pages (I).Source = 1 and then Pages (I).Page = Page then
               return I;
            end if;
         end loop;
         return 0;
      end Position;
   begin
      for E of List loop
         declare
            Title : constant Wide_Wide_String := UTF.Decode (To_String (E.Title));
         begin
            Result.Append
              (Pdflib.Page_Copies.Outline_Entry'(Title => Ada.Strings.Wide_Wide_Unbounded.To_Unbounded_Wide_Wide_String
                  (Title (Title'First .. Title'First - 1 + Natural'Min (Title'Length, Pdflib.Page_Copies.Max_Title))),
                Level => Positive'Min (E.Level, Pdflib.Page_Copies.Max_Outline_Depth),
                Page => Position (E.Page), Open => True));
         end;
      end loop;
      return Result;
   end For_Copy;

end Viewer_Outline_Edits;
