separate (Viewer_Desktop.Show)
package body Sidebar_Lists is
   use type Viewer_Details.Kind;
   function Included (Item : Viewer_Details.Kind) return Boolean is
     (case Panel_Mode is
         when Details => Item /= Viewer_Details.Widget,
         when Contents => Item = Viewer_Details.Outline,
         when Annotations => Item in Viewer_Details.Annotation | Viewer_Details.Field,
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
                  if Included (Item.Category) then
                     Total := Total + 1;
                  end if;
               end loop;
            end if;
            return Total;
      end case;
   end Row_Count;

   function Source_Row (Number : Positive) return Positive is
      Left : Natural := Number;
      P : Viewer_Details.Panel renames Tabs (Current).Panel;
   begin
      for I in 1 .. P.Entries.Last_Index loop
         if Included (P.Entries (I).Category) then
            Left := Left - 1;
            if Left = 0 then
               return I;
            end if;
         end if;
      end loop;
      raise Constraint_Error with "sidebar row outside current panel";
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
