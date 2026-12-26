with Ada.Directories;
with Ada.IO_Exceptions;
with Ada.Strings.Maps.Constants;
with Ada.Streams.Stream_IO;
with Ada.Strings.Fixed;
with Zlib;
package body Viewer_SyncTeX is
   use Ada.Strings.Unbounded;
   --  Scaled points in one PDF point: 65536 per TeX point, 72.27 TeX points per inch.
   Scaled_Per_Point : constant Long_Float := 65_536.0 * 72.27 / 72.0;
   Most_Tag : constant := 65_536;

   function Sidecar (Pdf_Path : String) return String is
      Stem : constant String :=
        (if Pdf_Path'Length > 4 and then Ada.Strings.Fixed.Translate
           (Pdf_Path (Pdf_Path'Last - 3 .. Pdf_Path'Last), Ada.Strings.Maps.Constants.Lower_Case_Map) = ".pdf"
         then Pdf_Path (Pdf_Path'First .. Pdf_Path'Last - 4) else Pdf_Path);
      function Present (Candidate : String) return Boolean is
        (Ada.Directories.Exists (Candidate)
         and then Ada.Directories."=" (Ada.Directories.Kind (Candidate), Ada.Directories.Ordinary_File));
   begin
      return (if Present (Stem & ".synctex.gz") then Stem & ".synctex.gz"
              elsif Present (Stem & ".synctex") then Stem & ".synctex" else "");
   end Sidecar;

   --  Drop the "./" components TeX engines leave in the paths they record.
   function Normal (Path : String) return String is
      Value : Unbounded_String := To_Unbounded_String (Path);
      At_Dot : Natural;
   begin
      loop
         At_Dot := Ada.Strings.Unbounded.Index (Value, "/./");
         exit when At_Dot = 0;
         Delete (Value, At_Dot, At_Dot + 1);
      end loop;
      if Length (Value) > 2 and then Slice (Value, 1, 2) = "./" then
         Delete (Value, 1, 2);
      end if;
      return To_String (Value);
   end Normal;

   function Same_File (Recorded, Wanted : String) return Boolean is
      A : constant String := Normal (Recorded);
      B : constant String := Normal (Wanted);
      function Ends (Long, Short : String) return Boolean is
        (Short'Length > 0 and then Long'Length > Short'Length
         and then Long (Long'Last - Short'Length + 1 .. Long'Last) = Short
         and then Long (Long'Last - Short'Length) in '/' | '\');
   begin
      return A = B or else Ends (A, B) or else Ends (B, A);
   end Same_File;

   --  How closely Recorded names Wanted: every component for the same path, else the number of components of
   --  the shorter when it ends the longer, else 0.
   function Score (Recorded, Wanted : String) return Natural is
      A : constant String := Normal (Recorded);
      B : constant String := Normal (Wanted);
      function Parts (Path : String) return Natural is
        (1 + Ada.Strings.Fixed.Count (Path, "/") + Ada.Strings.Fixed.Count (Path, "\"));
   begin
      if A = B then
         return Natural'Last;
      elsif not Same_File (A, B) then
         return 0;
      end if;
      return Natural'Min (Parts (A), Parts (B));
   end Score;

   procedure Parse (Text : String; Item : out Index; Valid : out Boolean) is
      Unit, Magnification : Long_Float := 1.0;
      X_Offset, Y_Offset : Long_Float := 0.0;
      Page : Natural := 0;
      Content, Seen_Header : Boolean := False;
      First : Positive := Text'First;

      --  Read a signed integer at Line (P ..) and step past it.
      procedure Number (Line : String; P : in out Positive; Value : out Long_Float; Good : in out Boolean) is
         Start : constant Positive := P;
         Negative : constant Boolean := P <= Line'Last and then Line (P) = '-';
         Amount : Long_Float := 0.0;
      begin
         if Negative then
            P := P + 1;
         end if;
         while P <= Line'Last and then Line (P) in '0' .. '9' loop
            Amount := Amount * 10.0 + Long_Float (Character'Pos (Line (P)) - Character'Pos ('0'));
            P := P + 1;
         end loop;
         Good := Good and then P > Start + (if Negative then 1 else 0) and then Amount < 1.0E15;
         Value := (if Negative then -Amount else Amount);
      end Number;

      procedure Skip (Line : String; P : in out Positive; Mark : Character; Good : in out Boolean) is
      begin
         Good := Good and then P <= Line'Last and then Line (P) = Mark;
         P := P + 1;
      end Skip;

      function Points (Value, Offset : Long_Float) return Long_Float is
        ((Value * Unit * Magnification / 1000.0 + Offset) / Scaled_Per_Point);

      procedure Header_Field (Line : String) is
         Colon : constant Natural := Ada.Strings.Fixed.Index (Line, ":");
         Value : Long_Float := 0.0;
         P : Positive := Colon + 1;
         Good : Boolean := True;
      begin
         if Colon = 0 then
            return;
         end if;
         Number (Line, P, Value, Good);
         if not Good then
            return;
         end if;
         declare
            Key : constant String := Line (Line'First .. Colon - 1);
         begin
            if Key = "Unit" and then Value > 0.0 then
               Unit := Value;
            elsif Key = "Magnification" and then Value > 0.0 then
               Magnification := Value;
            elsif Key = "X Offset" then
               X_Offset := Value;
            elsif Key = "Y Offset" then
               Y_Offset := Value;
            end if;
         end;
      end Header_Field;

      procedure Input_Line (Line : String) is
         Colon : constant Natural := Ada.Strings.Fixed.Index (Line, ":", Line'First + 6);
         P : Positive := Line'First + 6;
         Tag : Long_Float := 0.0;
         Good : Boolean := True;
      begin
         Number (Line, P, Tag, Good);
         if Good and then Colon = P and then Tag in 1.0 .. Long_Float (Most_Tag) then
            while Item.Inputs.Last_Index < Natural (Tag) loop
               Item.Inputs.Append (Null_Unbounded_String);
            end loop;
            Item.Inputs (Natural (Tag)) := To_Unbounded_String (Line (Colon + 1 .. Line'Last));
         end if;
      end Input_Line;

      procedure Record_Line (Line : String) is
         P : Positive := Line'First + 1;
         Good : Boolean := True;
         Tag, Number_Of_Line, Column, X, Y, W, H, D : Long_Float := 0.0;
         Boxed : constant Boolean := Line (Line'First) in '[' | '(' | 'h' | 'v';
      begin
         Number (Line, P, Tag, Good);
         Skip (Line, P, ',', Good);
         Number (Line, P, Number_Of_Line, Good);
         if P <= Line'Last and then Line (P) = ',' then
            P := P + 1;
            Number (Line, P, Column, Good);
         end if;
         Skip (Line, P, ':', Good);
         Number (Line, P, X, Good);
         Skip (Line, P, ',', Good);
         Number (Line, P, Y, Good);
         if Boxed then
            Skip (Line, P, ':', Good);
            Number (Line, P, W, Good);
            Skip (Line, P, ',', Good);
            Number (Line, P, H, Good);
            Skip (Line, P, ',', Good);
            Number (Line, P, D, Good);
         end if;
         if Good and then Page > 0 and then Tag in 1.0 .. Long_Float (Most_Tag) and then Number_Of_Line >= 1.0
           and then Item.Records.Last_Index < Most_Records
         then
            Item.Records.Append
              (Node'(Kind => (if Boxed and then W > 0.0 then Box else Point), Page => Page, Tag => Positive (Tag),
                Line => Natural (Long_Float'Min (Number_Of_Line, Long_Float (Natural'Last))),
                X => Points (X, X_Offset), Y => Points (Y, Y_Offset), Width => Points (W, 0.0),
                Height => Points (H, 0.0), Depth => Points (D, 0.0)));
         end if;
      end Record_Line;

      procedure Page_Line (Line : String) is
         P : Positive := Line'First + 1;
         Value : Long_Float := 0.0;
         Good : Boolean := True;
      begin
         Number (Line, P, Value, Good);
         Page := (if Line (Line'First) = '{' and then Good and then Value in 1.0 .. 1.0E9 then Natural (Value) else 0);
      end Page_Line;

      procedure One_Line (Line : String) is
      begin
         if Line'Length = 0 then
            return;
         elsif Line'Length > 14 and then Line (Line'First .. Line'First + 15 - 1) = "SyncTeX Version" then
            Seen_Header := True;
         elsif Line'Length > 6 and then Line (Line'First .. Line'First + 5) = "Input:" then
            Input_Line (Line);
         elsif Line = "Content:" then
            Content := True;
         elsif not Content then
            Header_Field (Line);
         elsif Line (Line'First) in '{' | '}' then
            Page_Line (Line);
         elsif Line (Line'First) in '[' | '(' | 'h' | 'v' | 'x' | 'k' | 'g' | '$' then
            Record_Line (Line);
         end if;
      end One_Line;
   begin
      Item := (others => <>);
      for I in Text'Range loop
         if Text (I) = ASCII.LF then
            One_Line (Text (First .. (if I > First and then Text (I - 1) = ASCII.CR then I - 2 else I - 1)));
            First := I + 1;
         end if;
      end loop;
      if First <= Text'Last then
         One_Line (Text (First .. Text'Last));
      end if;
      Valid := Seen_Header and then Item.Records.Last_Index < Most_Records;
   end Parse;

   procedure Load (Path : String; Item : out Index; Valid : out Boolean) is
      use Ada.Streams.Stream_IO;
      File : File_Type;
   begin
      Item := (others => <>);
      Valid := False;
      if not Ada.Directories.Exists (Path)
        or else Ada.Directories."<" (Ada.Directories.File_Size (Most_Input_Bytes), Ada.Directories.Size (Path))
      then
         return;
      end if;
      Open (File, In_File, Path);
      declare
         Bytes : Zlib.Byte_Array (0 .. Natural (Size (File)) - 1);
         Status : Zlib.Status_Code;
      begin
         Zlib.Byte_Array'Read (Stream (File), Bytes);
         Close (File);
         if Zlib.Looks_Like_GZip_Header (Bytes) then
            declare
               Plain : constant Zlib.Byte_Array :=
                 Zlib.Inflate_Limited (Bytes, Zlib.GZip, Most_Text_Bytes, Status);
               Text : String (1 .. Plain'Length);
               use type Zlib.Status_Code;
            begin
               if Status /= Zlib.Ok then
                  return;
               end if;
               for I in Plain'Range loop
                  Text (I - Plain'First + 1) := Character'Val (Plain (I));
               end loop;
               Parse (Text, Item, Valid);
            end;
         else
            declare
               Text : String (1 .. Bytes'Length);
            begin
               for I in Bytes'Range loop
                  Text (I - Bytes'First + 1) := Character'Val (Bytes (I));
               end loop;
               Parse (Text, Item, Valid);
            end;
         end if;
      end;
   exception
      when Ada.IO_Exceptions.Name_Error | Ada.IO_Exceptions.Use_Error | Ada.IO_Exceptions.Device_Error
         | Ada.IO_Exceptions.End_Error | Storage_Error =>
         if Is_Open (File) then
            Close (File);
         end if;
         Item := (others => <>);
         Valid := False;
   end Load;

   function Inverse (Item : Index; Place : Location) return Source is
      Best : Natural := 0;
      Best_Area, Best_Distance : Long_Float := Long_Float'Last;
   begin
      for I in 1 .. Item.Records.Last_Index loop
         declare
            R : Node renames Item.Records (I);
         begin
            if R.Page = Place.Page then
               if R.Kind = Box and then Place.X in R.X .. R.X + R.Width
                 and then Place.Y in R.Y - R.Height .. R.Y + R.Depth
               then
                  if R.Width * (R.Height + R.Depth) < Best_Area then
                     Best := I;
                     Best_Area := R.Width * (R.Height + R.Depth);
                  end if;
               elsif Best_Area = Long_Float'Last
                 and then (R.X - Place.X) ** 2 + (R.Y - Place.Y) ** 2 < Best_Distance
               then
                  Best := I;
                  Best_Distance := (R.X - Place.X) ** 2 + (R.Y - Place.Y) ** 2;
               end if;
            end if;
         end;
      end loop;
      if Best = 0 or else Item.Records (Best).Tag > Item.Inputs.Last_Index then
         return (others => <>);
      end if;
      return (Item.Inputs (Item.Records (Best).Tag), Item.Records (Best).Line);
   end Inverse;

   function Forward (Item : Index; File : String; Line : Positive) return Location is
      Best, Chosen, Closest : Natural := 0;
   begin
      --  The input that names File most closely; of equals, the one read first.
      for T in 1 .. Item.Inputs.Last_Index loop
         if Score (To_String (Item.Inputs (T)), File) > Closest then
            Closest := Score (To_String (Item.Inputs (T)), File);
            Chosen := T;
         end if;
      end loop;
      for I in 1 .. Item.Records.Last_Index loop
         declare
            R : Node renames Item.Records (I);
         begin
            if Chosen > 0 and then R.Line >= Line and then R.Tag = Chosen
              and then (Best = 0 or else R.Line < Item.Records (Best).Line)
            then
               Best := I;
               exit when R.Line = Line;
            end if;
         end;
      end loop;
      if Best = 0 then
         return (others => <>);
      end if;
      return (Item.Records (Best).Page, Item.Records (Best).X, Item.Records (Best).Y);
   end Forward;

   procedure Split_Target (Value : String; File : out Unbounded_String; Line : out Natural) is
      Colon : constant Natural := Ada.Strings.Fixed.Index (Value, ":");
   begin
      File := Null_Unbounded_String;
      Line := 0;
      if Colon <= Value'First or else Colon = Value'Last or else Colon - Value'First > 9 then
         return;
      end if;
      for C of Value (Value'First .. Colon - 1) loop
         if C not in '0' .. '9' then
            return;
         end if;
      end loop;
      Line := Natural'Value (Value (Value'First .. Colon - 1));
      File := To_Unbounded_String (Value (Colon + 1 .. Value'Last));
   end Split_Target;
end Viewer_SyncTeX;
