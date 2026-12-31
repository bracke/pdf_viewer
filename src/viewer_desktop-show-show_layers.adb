separate (Viewer_Desktop.Show)
procedure Show_Layers (T : in out View; Partial : Boolean := False) is
   use type Viewer_Details.Kind;
   use type Pdflib.Optional_Content.Layer_Id;
   Found : Viewer_Details.Rows.Vector;

   --  A layer's row text: its name, its state, and whether it is locked; a label's name alone.
   function Caption (Item : Viewer_Layers.Summary) return String is
     (if Item.Layer = 0 then To_String (Item.Name)
      else Text ("layer") & "  " & (if Length (Item.Name) > 0 then To_String (Item.Name) else Text ("layer_unnamed"))
           & "  " & Text (if Item.On then "on_state" else "off_state")
           & (if Item.Locked then "  " & Text ("layer_locked") else ""));

   --  The rows of Category Layer, taken out of Items.
   procedure Drop_Layers (Items : in out Viewer_Details.Rows.Vector) is
   begin
      for I in reverse 1 .. Items.Last_Index loop
         if Items (I).Category = Viewer_Details.Layer then
            Items.Delete (I);
         end if;
      end loop;
   end Drop_Layers;

   Before : Natural := 0;
begin
   for K in 1 .. T.Layers.Last_Index loop
      Found.Append
        (Viewer_Details.Row'(Category => Viewer_Details.Layer,
                             Caption => To_Unbounded_String (Caption (T.Layers (K))),
                             Level => T.Layers (K).Level + 1, Field_Name => T.Layers (K).Name,
                             Position => K, Locked => T.Layers (K).Locked, others => <>));
   end loop;
   if Partial then
      Found.Append
        (Viewer_Details.Row'(Category => Viewer_Details.Layer,
                             Caption => To_Unbounded_String (Text ("layers_partial")), others => <>));
   end if;
   Drop_Layers (T.Files);
   T.Files.Append (Found);
   if T.Panel.Page > 0 then
      Drop_Layers (T.Panel.Entries);
      --  After the signatures, attachments and media at the top of the panel.
      while Before < T.Panel.Entries.Last_Index
        and then T.Panel.Entries (Before + 1).Category in
          Viewer_Details.Signature | Viewer_Details.Attachment | Viewer_Details.Media
      loop
         Before := Before + 1;
      end loop;
      T.Panel.Entries.Insert_Vector (Before + 1, Found);
   end if;
   Win.Dirty := True;
end Show_Layers;
