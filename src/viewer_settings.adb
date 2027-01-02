with Ada.Directories;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Guikit.Utf8;
with Hostkit.Fs;
with Tomllib.Documents; use Tomllib.Documents;
with Tomllib.Errors;
with Tomllib.Parsers;
with Tomllib.Serializers;

package body Viewer_Settings is
   procedure Remember (Value : in out Config; Path : String) is
      Ignored : Boolean;
   begin
      Remember (Value, Path, Ignored);
   end Remember;

   procedure Remember (Value : in out Config; Path : String; Changed : out Boolean) is
      Name : constant String := Ada.Directories.Full_Name (Path);
      Index : constant Natural := Value.Recent.Find_Index (Name);
   begin
      Changed := False;
      if Name'Length > 4096 or else not Guikit.Utf8.Is_Valid (Name) or else Index = 1 then
         return;
      elsif Index > 0 then
         Value.Recent.Delete (Index);
      elsif Value.Recent.Last_Index >= 20 then
         Value.Recent.Delete_Last;
      end if;
      Value.Recent.Prepend (Name);
      Changed := True;
   end Remember;

   Unknown_Schema : exception;
   function Read_Keys (D : in out Document; Value : in out Config) return Boolean is
      List : Node;
   begin
      List := D.Find ("shortcuts");
      if List /= No_Node then
         if D.Kind (List) /= Array_Value or else D.Length (List) not in 9 | Value.Bindings'Length then
            return False;
         end if;
         for I in 1 .. D.Length (List) loop
            Value.Bindings (I) := Action'Value (D.As_String (D.Element (List, I)));
            if Value.Bindings (I) /= Unassigned and then
              (for some J in 1 .. I - 1 => Value.Bindings (J) = Value.Bindings (I))
            then
               return False;
            end if;
         end loop;
      end if;
      return True;
   end Read_Keys;

   function Read_Recent (D : in out Document; Value : in out Config) return Boolean is
      List : Node;
   begin
      List := D.Find ("recent");
      if D.Kind (List) /= Array_Value or else D.Length (List) > 20 then
         return False;
      end if;
      Value.Recent.Clear;
      for I in 1 .. D.Length (List) loop
         declare
            Name : constant String := D.As_String (D.Element (List, I));
         begin
            if Name'Length not in 1 .. 4096 or else Value.Recent.Contains (Name)
              or else not Guikit.Utf8.Is_Valid (Name) or else (for some C of Name => C = ASCII.NUL)
            then
               return False;
            end if;
            Value.Recent.Append (Name);
         end;
      end loop;
      return True;
   end Read_Recent;

   function Valid_Path (Name : String) return Boolean is
     (Name'Length in 1 .. 4096 and then Guikit.Utf8.Is_Valid (Name) and then (for all C of Name => C /= ASCII.NUL));

   --  Read the saved windows: an array of path arrays and a matching array of selected tabs.
   function Read_Session (D : in out Document; Value : in out Config) return Boolean is
      List : constant Node := D.Find ("windows");
      Chosen : constant Node := D.Find ("active");
   begin
      Value.Session.Clear;
      if List = No_Node then
         return True;
      elsif D.Kind (List) /= Array_Value or else D.Kind (Chosen) /= Array_Value
        or else D.Length (List) > Session_Windows or else D.Length (Chosen) /= D.Length (List)
      then
         return False;
      end if;
      for I in 1 .. D.Length (List) loop
         declare
            Files : constant Node := D.Element (List, I);
            Item : Saved_Window;
         begin
            if D.Kind (Files) /= Array_Value or else D.Length (Files) > Session_Tabs then
               return False;
            end if;
            for J in 1 .. D.Length (Files) loop
               declare
                  Name : constant String := D.As_String (D.Element (Files, J));
               begin
                  if not Valid_Path (Name) then
                     return False;
                  end if;
                  Item.Files.Append (Name);
               end;
            end loop;
            Item.Active := Natural (D.As_Integer (D.Element (Chosen, I)));
            if Item.Active > Natural (Item.Files.Length) then
               return False;
            end if;
            Value.Session.Append (Item);
         end;
      end loop;
      return True;
   end Read_Session;

   --  Read the optional on and off preferences that are present.
   procedure Read_Switches (D : in out Document; Value : in out Config) is
      procedure Switch (Key : String; Item : in out Boolean) is
      begin
         if D.Find (Key) /= No_Node then
            Item := D.As_Boolean (D.Find (Key));
         end if;
      end Switch;
   begin
      Switch ("separate_cover", Value.Separate_Cover);
      Switch ("auto_reload", Value.Auto_Reload);
      Switch ("restore_session", Value.Restore_Session);
      Switch ("dark_pages", Value.Dark_Pages);
      Switch ("system_trust", Value.System_Trust);
      Switch ("auto_revocation", Value.Auto_Revocation);
   end Read_Switches;

   function Decode (Data : String; Value : out Config) return Boolean is
      D : Document;
      Error : Tomllib.Errors.Error_Info;
   begin
      Tomllib.Parsers.Parse (Data, D, Error, (Max_Depth => 4, Max_Length => 524_288));
      if Tomllib.Errors.Failed (Error) then
         return False;
      elsif D.As_Integer (D.Find ("schema")) /= 1 then
         raise Unknown_Schema;
      end if;
      Value := (others => <>);
      if D.Find ("locale") /= No_Node then
         Value.Locale := Language'Value (D.As_String (D.Find ("locale")));
      end if;
      Read_Switches (D, Value);
      if D.Find ("source_editor") /= No_Node and then D.As_String (D.Find ("source_editor"))'Length <= 1024 then
         Value.Source_Editor := Ada.Strings.Unbounded.To_Unbounded_String (D.As_String (D.Find ("source_editor")));
      end if;
      if D.Find ("pen_color") /= No_Node then
         Value.Pen_Color := Natural (D.As_Integer (D.Find ("pen_color")));
      end if;
      if D.Find ("signature_picture") /= No_Node
        and then D.As_String (D.Find ("signature_picture"))'Length <= Longest_Signature
      then
         Value.Signature_Picture :=
           Ada.Strings.Unbounded.To_Unbounded_String (D.As_String (D.Find ("signature_picture")));
      end if;
      if D.Find ("signature_opacity") /= No_Node
        and then D.As_Integer (D.Find ("signature_opacity")) in 5 .. 100
      then
         Value.Signature_Opacity := Positive (D.As_Integer (D.Find ("signature_opacity")));
      end if;
      if D.Find ("picture_resolution") /= No_Node
        and then D.As_Integer (D.Find ("picture_resolution")) in 36 .. 2_400
      then
         Value.Picture_Resolution := Positive (D.As_Integer (D.Find ("picture_resolution")));
      end if;
      if D.Find ("picture_quality") /= No_Node and then D.As_Integer (D.Find ("picture_quality")) in 1 .. 100 then
         Value.Picture_Quality := Positive (D.As_Integer (D.Find ("picture_quality")));
      end if;
      if D.Find ("pen_width") /= No_Node then
         Value.Pen_Width := Positive (D.As_Integer (D.Find ("pen_width")));
      end if;
      if D.Find ("advance_seconds") /= No_Node then
         Value.Advance_Seconds := Positive (D.As_Integer (D.Find ("advance_seconds")));
      end if;
      if D.Find ("archival_level") /= No_Node then
         Value.Archival_Level := Positive (D.As_Integer (D.Find ("archival_level")));
      end if;
      if D.Find ("image_dpi") /= No_Node then
         Value.Image_DPI := Positive (D.As_Integer (D.Find ("image_dpi")));
      end if;
      Value.Width := Positive (D.As_Integer (D.Find ("width")));
      Value.Height := Positive (D.As_Integer (D.Find ("height")));
      Value.Theme := Guikit.Draw.Theme_Kind'Value (D.As_String (D.Find ("theme")));
      if D.Find ("mode") /= No_Node then
         Value.Mode := Natural (D.As_Integer (D.Find ("mode")));
      end if;
      return Read_Keys (D, Value) and then Read_Recent (D, Value) and then Read_Session (D, Value);
   exception
      when Constraint_Error | Kind_Error => return False;
   end Decode;

   function Load (Store : Viewer_Files.Owner; Value : out Config) return Boolean is
      Path : constant String := Viewer_Files.Folder (Store) & "settings.toml";
   begin
      Value := (others => <>);
      if Viewer_Files.Folder (Store) /= "" then
         if Hostkit.Fs.Entry_Is_Absent (Path) then
            if Hostkit.Fs.Entry_Is_Absent (Path & ".bak") then
               return True;
            end if;
         elsif Decode (To_String (Viewer_Files.Read (Path, 524_288)), Value) then
            return True;
         end if;
         if not Hostkit.Fs.Entry_Is_Absent (Path & ".bak") then
            declare
               Backup : constant String := To_String (Viewer_Files.Read (Path & ".bak", 524_288));
            begin
               if Decode (Backup, Value) and then
                 (not Viewer_Files.Writable (Store) or else Viewer_Files.Write (Path, Backup, True))
               then
                  Value.Recovered := True;
                  return True;
               end if;
            end;
         end if;
      end if;
      Value := (Writable => False, others => <>);
      return False;
   exception
      when Unknown_Schema | Viewer_Files.File_Error =>
         Value := (Writable => False, others => <>);
         return False;
   end Load;

   --  Add the saved windows to the preferences document, when there are any.
   procedure Put_Session (D : in out Document; Root : Node; Value : Config) is
      Windows : constant Node := D.New_Array;
      Active : constant Node := D.New_Array;
   begin
      if Value.Session.Is_Empty then
         return;
      end if;
      for Item of Value.Session loop
         declare
            Files : constant Node := D.New_Array;
         begin
            for Name of Item.Files loop
               D.Append (Files, D.New_String (Name));
            end loop;
            D.Append (Windows, Files);
            D.Append (Active, D.New_Integer (Long_Long_Integer (Item.Active)));
         end;
      end loop;
      D.Set (Root, "windows", Windows);
      D.Set (Root, "active", Active);
   end Put_Session;

   function Save (Store : Viewer_Files.Owner; Value : Config) return Boolean is
      D : Document;
      Root : constant Node := D.Root;
      List : constant Node := D.New_Array;
      Keys : constant Node := D.New_Array;
      Path : constant String := Viewer_Files.Folder (Store) & "settings.toml";
      Check : Config;
   begin
      if not Viewer_Files.Writable (Store) or else not Value.Writable or else Value.Recent.Last_Index > 20 then
         return False;
      end if;
      D.Set (Root, "schema", D.New_Integer (1));
      D.Set (Root, "width", D.New_Integer (Long_Long_Integer (Value.Width)));
      D.Set (Root, "height", D.New_Integer (Long_Long_Integer (Value.Height)));
      D.Set (Root, "theme", D.New_String (Value.Theme'Image));
      D.Set (Root, "locale", D.New_String (Value.Locale'Image));
      D.Set (Root, "separate_cover", D.New_Boolean (Value.Separate_Cover));
      D.Set (Root, "auto_reload", D.New_Boolean (Value.Auto_Reload));
      D.Set (Root, "dark_pages", D.New_Boolean (Value.Dark_Pages));
      D.Set (Root, "system_trust", D.New_Boolean (Value.System_Trust));
      D.Set (Root, "auto_revocation", D.New_Boolean (Value.Auto_Revocation));
      D.Set (Root, "advance_seconds", D.New_Integer (Long_Long_Integer (Value.Advance_Seconds)));
      D.Set (Root, "image_dpi", D.New_Integer (Long_Long_Integer (Value.Image_DPI)));
      D.Set (Root, "archival_level", D.New_Integer (Long_Long_Integer (Value.Archival_Level)));
      D.Set (Root, "picture_resolution", D.New_Integer (Long_Long_Integer (Value.Picture_Resolution)));
      D.Set (Root, "picture_quality", D.New_Integer (Long_Long_Integer (Value.Picture_Quality)));
      D.Set (Root, "pen_color", D.New_Integer (Long_Long_Integer (Value.Pen_Color)));
      D.Set (Root, "pen_width", D.New_Integer (Long_Long_Integer (Value.Pen_Width)));
      D.Set (Root, "signature_picture", D.New_String (Ada.Strings.Unbounded.To_String (Value.Signature_Picture)));
      D.Set (Root, "signature_opacity", D.New_Integer (Long_Long_Integer (Value.Signature_Opacity)));
      D.Set (Root, "source_editor", D.New_String (Ada.Strings.Unbounded.To_String (Value.Source_Editor)));
      for Item of Value.Bindings loop
         D.Append (Keys, D.New_String (Item'Image));
      end loop;
      D.Set (Root, "shortcuts", Keys);
      D.Set (Root, "mode", D.New_Integer (Long_Long_Integer (Value.Mode)));
      for Item of Value.Recent loop
         D.Append (List, D.New_String (Item));
      end loop;
      D.Set (Root, "recent", List);
      D.Set (Root, "restore_session", D.New_Boolean (Value.Restore_Session));
      Put_Session (D, Root, Value);
      declare
         Data : constant String := Tomllib.Serializers.To_String (D);
      begin
         if not Decode (Data, Check) then
            return False;
         elsif not Hostkit.Fs.Entry_Is_Absent (Path) then
            declare
               Old : constant String := To_String (Viewer_Files.Read (Path, 524_288));
            begin
               if not Decode (Old, Check) then
                  return False;
               elsif Old = Data then
                  return True;
               elsif not Viewer_Files.Write (Path & ".bak",
                  (if (for some Item of Check.Recent => not Value.Recent.Contains (Item)) then Data else Old), True)
               then
                  return False;
               end if;
            end;
         end if;
         return Viewer_Files.Write (Path, Data, True);
      end;
   exception
      when Unknown_Schema | Viewer_Files.File_Error | Constraint_Error | Kind_Error => return False;
   end Save;
end Viewer_Settings;
