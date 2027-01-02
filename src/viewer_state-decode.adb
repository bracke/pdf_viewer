separate (Viewer_State)
function Decode (Data : String; Value : in out Snapshot) return Outcome is
   D : Document;
   Error : Jsonlib.Errors.Error_Info;
   Root, List : Node;
   V : Snapshot := Value;
   Count : Natural := 0;
   function Member (Obj : Node; Key : String; Kind : Value_Kind) return Node is
      N : constant Node := D.Member (Obj, Key);
   begin
      if not Is_Present (N) or else D.Kind (N) /= Kind then
         raise Bad;
      end if;
      return N;
   end Member;
   function Number (Obj : Node; Key : String) return Natural is
     (Natural (D.As_Integer (Member (Obj, Key, Integer_Value))));
   function Text (Obj : Node; Key : String) return String is (D.As_String (Member (Obj, Key, String_Value)));
   function Flag (Key : String) return Boolean is (D.As_Boolean (Member (Root, Key, Boolean_Value)));
   function Real (N : Node) return Long_Float is
   begin
      if not Is_Present (N) or else D.Kind (N) not in Integer_Value | Float_Value then
         raise Bad;
      end if;
      return D.As_Float (N);
   end Real;
   function Anchor (Obj : Node) return Geo.Point is (Real (D.Member (Obj, "x")), Real (D.Member (Obj, "y")));
   procedure Read_Boxes (Boxes : Node; M : in out Mark) is
   begin
      Count := Count + D.Length (Boxes);
      if Count > 8192 then
         raise Bad;
      end if;
      for J in 1 .. D.Length (Boxes) loop
         declare
            Q : constant Node := D.Element (Boxes, J);
            B : Viewer_Text.Region;
         begin
            if D.Kind (Q) /= Array_Value or else D.Length (Q) /= 9 or else D.Kind (D.Element (Q, 1)) /= Integer_Value
            then
               raise Bad;
            end if;
            B.Page := Positive (D.As_Integer (D.Element (Q, 1)));
            for K in 1 .. 4 loop
               B.Box (K) := (Real (D.Element (Q, 2 * K)), Real (D.Element (Q, 2 * K + 1)));
            end loop;
            M.Boxes.Append (B);
         end;
      end loop;
   end Read_Boxes;

   --  A drawing's strokes, each a flat array of x and y; older files have none.
   procedure Read_Strokes (Obj : Node; M : in out Mark) is
      Strokes : Node;
   begin
      if not Is_Present (D.Member (Obj, "strokes")) then
         return;
      end if;
      Strokes := Member (Obj, "strokes", Array_Value);
      if Is_Present (D.Member (Obj, "width")) then
         M.Width := Number (Obj, "width");
      end if;
      if Is_Present (D.Member (Obj, "opacity")) then
         M.Opacity := Number (Obj, "opacity");
      end if;
      if D.Length (Strokes) > Most_Strokes then
         raise Bad;
      end if;
      for I in 1 .. D.Length (Strokes) loop
         declare
            Line : constant Node := D.Element (Strokes, I);
            S : Point_Lists.Vector;
         begin
            if D.Kind (Line) /= Array_Value or else D.Length (Line) mod 2 /= 0 or else D.Length (Line) > 2 * Most_Points
            then
               raise Bad;
            end if;
            for K in 1 .. D.Length (Line) / 2 loop
               S.Append (Geo.Point'(Real (D.Element (Line, 2 * K - 1)), Real (D.Element (Line, 2 * K))));
            end loop;
            M.Strokes.Append (S);
         end;
      end loop;
   end Read_Strokes;

   procedure Read_Mark (Obj : Node) is
      M : Mark;
   begin
      M.Id := Text (Obj, "id");
      M.Created := Text (Obj, "created");
      M.Modified := Text (Obj, "modified");
      M.Kind := Mark_Kind'Value (Text (Obj, "kind"));
      M.Anchor := Anchor (Obj);
      M.Page := Number (Obj, "page");
      M.Color := Number (Obj, "color");
      M.Body_Text := To_Unbounded_String (Text (Obj, "note"));
      if Is_Present (D.Member (Obj, "reply_to")) then
         M.Reply_To := Text (Obj, "reply_to");
      end if;
      if Is_Present (D.Member (Obj, "reply_to_annotation")) then
         M.Reply_To_Annotation := Number (Obj, "reply_to_annotation");
      end if;
      if Is_Present (D.Member (Obj, "state")) then
         M.State := Pdflib.Annotations.State_Of (Text (Obj, "state"), "");
      end if;
      if Is_Present (D.Member (Obj, "icon")) then
         M.Icon := Pdflib.Annotations.Icon_Of (Text (Obj, "icon"));
      end if;
      if not V.Encrypted then
         M.Label := To_Unbounded_String (Text (Obj, "label"));
         M.Quote := To_Unbounded_String (Text (Obj, "quote"));
      elsif Is_Present (D.Member (Obj, "quote")) or else Is_Present (D.Member (Obj, "label")) then
         raise Bad;
      end if;
      Read_Boxes (Member (Obj, "quads", Array_Value), M);
      Read_Strokes (Obj, M);
      V.Entries.Append (M);
   end Read_Mark;

   --  Entered form values; older files have none.
   procedure Read_Fields is
      Fields : Node;
   begin
      V.Fields.Clear;
      if not Is_Present (D.Member (Root, "fields")) then
         return;
      elsif V.Encrypted then
         raise Bad;
      end if;
      Fields := Member (Root, "fields", Array_Value);
      if D.Length (Fields) > Most_Fields then
         raise Bad;
      end if;
      for I in 1 .. D.Length (Fields) loop
         if D.Kind (D.Element (Fields, I)) /= Object_Value then
            raise Bad;
         end if;
         V.Fields.Append (Field_Value'(To_Unbounded_String (Text (D.Element (Fields, I), "name")),
                                       To_Unbounded_String (Text (D.Element (Fields, I), "value"))));
      end loop;
   end Read_Fields;

   --  A change's new frame, colour and link target, which older files and other changes do not have.
   procedure Read_Frame (Obj : Node; C : in out Annotation_Change) is
   begin
      if Is_Present (D.Member (Obj, "frame_left")) then
         C.Moved := True;
         C.Frame := ((Real (D.Member (Obj, "frame_left")), Real (D.Member (Obj, "frame_bottom"))),
                     (Real (D.Member (Obj, "frame_right")), Real (D.Member (Obj, "frame_top"))));
      end if;
      if Is_Present (D.Member (Obj, "color")) then
         C.Recoloured := True;
         C.Color := Number (Obj, "color");
      end if;
      if Is_Present (D.Member (Obj, "target_page")) then
         C.Retargeted := True;
         C.Target_Page := Number (Obj, "target_page");
         C.URI := To_Unbounded_String (Text (Obj, "uri"));
      end if;
   end Read_Frame;

   --  Changes to the document's own annotations; older files have none.
   procedure Read_Changes is
      Changes : Node;
      function Flag (Obj : Node; Key : String) return Boolean is (D.As_Boolean (Member (Obj, Key, Boolean_Value)));
   begin
      V.Changes.Clear;
      if not Is_Present (D.Member (Root, "annotations")) then
         return;
      elsif V.Encrypted then
         raise Bad;
      end if;
      Changes := Member (Root, "annotations", Array_Value);
      if D.Length (Changes) > Most_Changes then
         raise Bad;
      end if;
      for I in 1 .. D.Length (Changes) loop
         declare
            Obj : constant Node := D.Element (Changes, I);
         begin
            if D.Kind (Obj) /= Object_Value or else Number (Obj, "page") = 0 or else Number (Obj, "position") = 0
            then
               raise Bad;
            end if;
            V.Changes.Append
              (Annotation_Change'
                 (Page => Number (Obj, "page"), Position => Number (Obj, "position"), Removed => Flag (Obj, "removed"),
                  Retexted => Flag (Obj, "retexted"), Body_Text => To_Unbounded_String (Text (Obj, "text")),
                  Bounds => ((Real (D.Member (Obj, "left")), Real (D.Member (Obj, "bottom"))),
                             (Real (D.Member (Obj, "right")), Real (D.Member (Obj, "top")))),
                  others => <>));
            Read_Frame (Obj, V.Changes (V.Changes.Last_Index));
         end;
      end loop;
   end Read_Changes;

   --  Crop boxes for new PDFs of pages; older files have none. Valid checks their order and bounds.
   procedure Read_Crops is
      Crops : Node;
   begin
      V.Crops.Clear;
      if not Is_Present (D.Member (Root, "crops")) then
         return;
      end if;
      Crops := Member (Root, "crops", Array_Value);
      if D.Length (Crops) > Most_Crops then
         raise Bad;
      end if;
      for I in 1 .. D.Length (Crops) loop
         declare
            Obj : constant Node := D.Element (Crops, I);
         begin
            if D.Kind (Obj) /= Object_Value or else Number (Obj, "first") = 0 or else Number (Obj, "last") = 0 then
               raise Bad;
            end if;
            V.Crops.Append
              (Page_Crop'(First => Number (Obj, "first"), Last => Number (Obj, "last"),
                          Box => ((Real (D.Member (Obj, "left")), Real (D.Member (Obj, "bottom"))),
                                  (Real (D.Member (Obj, "right")), Real (D.Member (Obj, "top"))))));
         end;
      end loop;
   end Read_Crops;

   function Read_Rotation return Viewer_Layout.Rotation is
      Turn : constant Natural := Number (Root, "rotation");
   begin
      if Turn not in Viewer_Layout.Rotation then
         raise Bad;
      end if;
      return Turn;
   end Read_Rotation;
begin
   Jsonlib.Parsers.Parse (Data, D, Error, (Max_Depth => 8, Max_Length => Maximum, others => <>));
   if Jsonlib.Errors.Failed (Error) or else D.Kind (D.Root) /= Object_Value then
      return Damaged;
   end if;
   Root := D.Root;
   if Number (Root, "schema") /= 1 or else Text (Root, "fingerprint") /= V.Digest
     or else Text (Root, "basis") /= Basis or else Number (Root, "pages") /= V.Pages
     or else Flag ("repair") /= V.Repair or else Flag ("rebuilt") /= V.Rebuilt
     or else Flag ("encrypted") /= V.Encrypted
   then
      return Incompatible;
   end if;
   V.Revision := Number (Root, "revision");
   if V.Revision > Natural'Last - 1_000_000 then
      return Damaged;
   end if;
   V.Saved := V.Revision;
   V.Place := (Page => Number (Root, "page"), Anchor => Anchor (Root), Factor => Real (D.Member (Root, "zoom")),
               Turn => Read_Rotation, Mode => Number (Root, "mode"), Fit => Number (Root, "fit"));
   List := Member (Root, "marks", Array_Value);
   if D.Length (List) > 256 then
      return Damaged;
   end if;
   V.Entries.Clear;
   for I in 1 .. D.Length (List) loop
      Read_Mark (D.Element (List, I));
   end loop;
   Read_Fields;
   Read_Changes;
   Read_Crops;
   if not Valid (V) then
      return Damaged;
   end if;
   Value := V;
   return Ready;
exception
   when Bad | Kind_Error | Constraint_Error => return Damaged;
end Decode;
