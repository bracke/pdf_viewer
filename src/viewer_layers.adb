with Pdflib.Diagnostics;
with Pdflib.Layers;
with Viewer_Details;

package body Viewer_Layers is
   use type Pdflib.Status;
   use type Pdflib.Optional_Content.Layer_Id;

   procedure Read
     (Doc : Pdflib.Documents.Document; Cancel : Pdflib.Cancellation.Token_Access; Value : out Lists.Vector;
      Partial : out Boolean)
   is
      Found : Pdflib.Layers.Layer_List;
      Log : Pdflib.Diagnostics.Diagnostic_List;
      Code : Pdflib.Status;
   begin
      Value.Clear;
      Pdflib.Layers.Get_Layers (Doc, Found, Log, Code, Cancel);
      Partial := Code /= Pdflib.Success or else Found.Length > Most_Layers;
      if Code /= Pdflib.Success then
         return;
      end if;
      for I in 1 .. Natural'Min (Found.Length, Most_Layers) loop
         declare
            Info : constant Pdflib.Layers.Layer_Info := Found.Element (I);
         begin
            Value.Append
              (Summary'(Layer => Info.Layer, Name => Viewer_Details.Safe (Info.Name),
                        Level => Natural'Min (Info.Level, Deepest), On => Info.Initially_On,
                        Locked => Info.Locked, Radio => Info.Radio_Group));
         end;
      end loop;
   end Read;

   procedure Toggle (Value : in out Lists.Vector; Index : Positive; Changed : out Boolean) is
      Item : constant Summary := Value (Index);
      Now : constant Boolean := not Item.On;
   begin
      Changed := False;
      if Item.Layer = 0 or else Item.Locked then
         return;
      end if;
      for E of Value loop
         if E.Layer = Item.Layer then
            E.On := Now;
            Changed := True;
         elsif Now and then Item.Radio > 0 and then E.Radio = Item.Radio and then E.On and then not E.Locked then
            E.On := False;
         end if;
      end loop;
   end Toggle;

   function Choices (Value : Lists.Vector) return Pdflib.Optional_Content.Layer_Choices is
      Result : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices;
      Count : Natural := 0;
   begin
      for E of Value loop
         if E.Layer /= 0 and then Count < Result'Length
           and then (for all K in 1 .. Count => Result (K).Layer /= E.Layer)
         then
            Count := Count + 1;
            Result (Count) := (E.Layer, E.On);
         end if;
      end loop;
      return Result;
   end Choices;
end Viewer_Layers;
