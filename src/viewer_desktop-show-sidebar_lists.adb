with Ada.Containers.Vectors;
with Ada.Strings.UTF_Encoding;
with Ada.Strings.Wide_Wide_Fixed;
with Ada.Wide_Wide_Characters.Handling;
with Pdflib.Annotations;
separate (Viewer_Desktop.Show)
package body Sidebar_Lists is
   package Index_Vectors is new Ada.Containers.Vectors (Positive, Positive);
   use type Viewer_Details.Kind;
   --  Whether a comment holds the tab's comment filter in its kind, author, status or text, ignoring case.
   function Passes (Item : Viewer_Details.Row) return Boolean is
      Filter : constant String := To_String (Tabs (Current).Comment_Filter);
      --  Text in lower case, or empty when it is not UTF-8.
      function Folded (Value : String) return Wide_Wide_String is
      begin
         return Ada.Wide_Wide_Characters.Handling.To_Lower (UTF.Decode (Value));
      exception
         when Ada.Strings.UTF_Encoding.Encoding_Error =>  --  AQ: audited exception boundary. Not UTF-8: no match.
            return "";
      end Folded;
   begin
      if Filter'Length = 0 then
         return True;
      end if;
      declare
         Names : constant Viewer_Comment_Summary.Words := Summary_Words;
         Wanted : constant Wide_Wide_String := Folded (Filter);
         Words : constant Wide_Wide_String :=
           Folded (To_String (Names.Kinds (Item.Note_Kind)) & " " & To_String (Item.Author) & " "
                   & (if Pdflib.Annotations."=" (Item.Review, Pdflib.Annotations.No_State) then ""
                      else To_String (Names.States (Item.Review)))
                   & " " & To_String (Item.Caption) & " " & To_String (Item.Full_Text));
      begin
         return Wanted'Length > 0 and then Ada.Strings.Wide_Wide_Fixed.Index (Words, Wanted) > 0;
      end;
   end Passes;
   function Included (Item : Viewer_Details.Row) return Boolean is
     (case Panel_Mode is
         when Details => Item.Category /= Viewer_Details.Widget
                         and then (Item.Category /= Viewer_Details.Annotation or else Passes (Item)),
         when Contents => Item.Category = Viewer_Details.Outline,
         when Annotations => (Item.Category = Viewer_Details.Annotation and then Passes (Item))
                             or else (Item.Category = Viewer_Details.Field
                                      and then Length (Tabs (Current).Comment_Filter) = 0),
         when others => False);

   function Row_Count return Natural is
      T : View renames Tabs (Current);
      Total : Natural := 0;
   begin
      case Panel_Mode is
         when Results => return T.Reader.Hits.Last_Index;
         when Changes => return T.Changes.Last_Index;
         when Marks => return (if Has_State then States (T.Slot).Data.Entries.Last_Index else 0);
         when Thumbnails => return Inspect (App, T.Id).Pages;
         when others =>
            if T.Panel.Page = T.Page then
               for Item of T.Panel.Entries loop
                  if Included (Item) then
                     Total := Total + 1;
                  end if;
               end loop;
            end if;
            return Total;
      end case;
   end Row_Count;

   --  The entries the current panel lists, in the order shown: as the page gives them, or with the comments'
   --  threads sorted by the tab's comment order into the places comments hold, each reply staying under what it
   --  answers, and other rows where they are.
   function Shown_Order return Index_Vectors.Vector is
      T : View renames Tabs (Current);
      P : Viewer_Details.Panel renames T.Panel;
      Result, Slots, Sorted : Index_Vectors.Vector;
      --  The first entry of each thread, and the entry after its last, among Slots' entries.
      Starts, Ends : Index_Vectors.Vector;
      Names : constant Viewer_Comment_Summary.Words := Summary_Words;
      function Lower (Value : Unbounded_String) return Wide_Wide_String is
        (Ada.Wide_Wide_Characters.Handling.To_Lower (UTF.Decode (To_String (Value))));
      --  The status a thread's last status reply gives, or No_State.
      function Status_Of (Thread : Positive) return Pdflib.Annotations.Review_State is
         State : Pdflib.Annotations.Review_State := Pdflib.Annotations.No_State;
      begin
         for S in Starts (Thread) .. Ends (Thread) - 1 loop
            if Pdflib.Annotations."/=" (P.Entries (Slots (S)).Review, Pdflib.Annotations.No_State) then
               State := P.Entries (Slots (S)).Review;
            end if;
         end loop;
         return State;
      end Status_Of;
      --  Whether thread A goes before thread B; a thread without the value sorted on goes last.
      function Before (A, B : Positive) return Boolean is
         X : Viewer_Details.Row renames P.Entries (Slots (Starts (A)));
         Y : Viewer_Details.Row renames P.Entries (Slots (Starts (B)));
      begin
         case T.Comment_Sort is
            when By_Author =>
               return Length (X.Author) > 0
                 and then (Length (Y.Author) = 0 or else Lower (X.Author) < Lower (Y.Author));
            when By_Date =>
               return X.Modified (1) /= ' ' and then (Y.Modified (1) = ' ' or else X.Modified > Y.Modified);
            when By_Kind =>
               return Lower (Names.Kinds (X.Note_Kind)) < Lower (Names.Kinds (Y.Note_Kind));
            when By_Status =>
               declare
                  SA : constant Pdflib.Annotations.Review_State := Status_Of (A);
                  SB : constant Pdflib.Annotations.Review_State := Status_Of (B);
               begin
                  return Pdflib.Annotations."/=" (SA, Pdflib.Annotations.No_State)
                    and then (Pdflib.Annotations."=" (SB, Pdflib.Annotations.No_State)
                              or else Lower (Names.States (SA)) < Lower (Names.States (SB)));
               end;
            when In_Page_Order => return False;
         end case;
      end Before;
      Order : Index_Vectors.Vector;
   begin
      for I in 1 .. P.Entries.Last_Index loop
         if Included (P.Entries (I)) then
            Result.Append (I);
            if P.Entries (I).Category = Viewer_Details.Annotation then
               Slots.Append (I);
            end if;
         end if;
      end loop;
      if T.Comment_Sort = In_Page_Order or else Slots.Is_Empty then
         return Result;
      end if;
      for S in 1 .. Slots.Last_Index loop
         if S = 1 or else P.Entries (Slots (S)).Level = 1 then
            if not Starts.Is_Empty then
               Ends.Append (S);
            end if;
            Starts.Append (S);
         end if;
      end loop;
      Ends.Append (Slots.Last_Index + 1);
      --  A stable insertion sort of the threads.
      for Thread in 1 .. Starts.Last_Index loop
         declare
            Place : Natural := Order.Last_Index;
         begin
            while Place > 0 and then Before (Thread, Order (Place)) loop
               Place := Place - 1;
            end loop;
            Order.Insert (Place + 1, Thread);
         end;
      end loop;
      for Thread of Order loop
         for S in Starts (Thread) .. Ends (Thread) - 1 loop
            Sorted.Append (Slots (S));
         end loop;
      end loop;
      declare
         Next : Positive := 1;
      begin
         for R in 1 .. Result.Last_Index loop
            if P.Entries (Result (R)).Category = Viewer_Details.Annotation then
               Result (R) := Sorted (Next);
               Next := Next + 1;
            end if;
         end loop;
      end;
      return Result;
   end Shown_Order;

   function Source_Row (Number : Positive) return Positive is
      Order : constant Index_Vectors.Vector := Shown_Order;
   begin
      if Number > Order.Last_Index then
         raise Constraint_Error with "sidebar row outside current panel";
      end if;
      return Order (Number);
   end Source_Row;

   procedure Pick_Row (Number : Positive; Activate : Boolean) is
      T : View renames Tabs (Current);
      --  A layer row's entry, switched once the row is no longer referenced, since that changes the rows.
      Layer : Natural := 0;
   begin
      if Number > Row_Count then
         return;
      end if;
      T.Row := Number;
      if not Activate then
         return;
      end if;
      case Panel_Mode is
         when Results =>
            T.Reader.Chosen := Number;
            T.Reader.Reveal := True;
         when Marks =>
            declare
               M : Local.Mark renames States (T.Slot).Data.Entries (Number);
            begin
               Jump (M.Page);
               T.Anchor_Point := M.Anchor;
               T.Target := (Long_Float (Width) / 2.0, Long_Float (Height) / 2.0);
               T.Pinned := True;
            end;
         when Thumbnails => Jump (Shown (T, Number, Inspect (App, T.Id).Pages));
         when Changes => Jump (T.Changes (Number).Page);
         when others =>
            declare
               Item : Viewer_Details.Row renames T.Panel.Entries (Source_Row (Number));
            begin
               if Item.Category in Viewer_Details.Link | Viewer_Details.Outline then
                  Follow (Item.Target);
               elsif Item.Category = Viewer_Details.Attachment and then Enabled (Save_Attachment) then
                  Execute (Save_Attachment);
               elsif Item.Category = Viewer_Details.Media and then Item.Clip > 0 then
                  Play_Clip (Item.Clip);
               elsif Item.Category = Viewer_Details.Layer and then Item.Position > 0 then
                  Layer := Item.Position;
               else
                  Message := (if Item.Withheld then To_Unbounded_String (Text ("withheld")) else Item.Caption);
               end if;
            end;
      end case;
      if Layer > 0 then
         Switch_Layer (Layer);
      end if;
   end Pick_Row;
end Sidebar_Lists;
