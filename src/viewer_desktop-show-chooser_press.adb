separate (Viewer_Desktop.Show)
procedure Chooser_Press (Part : Chooser_Part; N : Natural := 0) is
   --  The entry chosen, or the name typed, opened: a folder is shown, a PDF opened in a tab. A typed name with a
   --  separator in it is a path, from the folder shown or from the root.
   procedure Open_Chosen is
      Typed : constant String := To_String (Folder.Nav.Typed);
   begin
      if (for some C of Typed => C in '/' | '\') then
         declare
            Path : constant String := Viewer_Chooser.Resolve (Folder, Typed);
         begin
            if Ada.Strings.Fixed.Index (Ada.Characters.Handling.To_Lower (Typed), ".pdf", Ada.Strings.Backward) =
              Typed'Last - 3
            then
               Choosing := False;
               Add (Path);
            else
               Browse (Path, Visit => True);
            end if;
         end;
      elsif Folder.Selected in 1 .. Folder.Names.Last_Index then
         declare
            Name : constant String := Folder.Names (Folder.Selected);
            Path : constant String := Viewer_Chooser.Resolve (Folder, Name);
         begin
            if Name (Name'Last) = '/' then
               Browse (Path, Visit => True);
            else
               Choosing := False;
               Add (Path);
            end if;
         end;
      end if;
   end Open_Chosen;
   --  The entry of row node N: the rows come after the other parts, from the first row shown.
   function Row_Of return Natural is
      Row : Natural := 0;
   begin
      for I in 1 .. Natural'Min (N, Chooser_Parts.Last_Index) loop
         Row := Row + (if Chooser_Parts (I) = Entry_Part then 1 else 0);
      end loop;
      return Viewer_Chooser.First (Folder, Chooser_Rows (Width, Height)) + Row - 1;
   end Row_Of;
   --  Back, Forward, Up or a breadcrumb: the folder it goes to shown.
   procedure Navigate is
      Path : Unbounded_String;
   begin
      if Part = Crumb_Part and then N in 1 .. Pane_Nodes.Last_Index then
         Browse (To_String (Pane_Nodes (N).Description), Visit => True);
      elsif Part in Back_Part | Forward_Part then
         Viewer_Chooser.Step (Folder, Part = Forward_Part, Path);
         if Length (Path) > 0 then
            Browse (To_String (Path));
         end if;
      elsif Part = Up_Part and then not Viewer_Chooser.Is_Root (To_String (Folder.Folder)) then
         Browse (Viewer_Chooser.Resolve (Folder, "../"), Visit => True);
      end if;
   end Navigate;
   --  A row: its entry chosen and opened.
   procedure Open_Row is
      Row : constant Natural := Row_Of;
   begin
      if Row in 1 .. Folder.Names.Last_Index then
         Folder.Selected := Row;
         Folder.Nav.Typed := Null_Unbounded_String;
         Open_Chosen;
      end if;
   end Open_Row;
begin
   if Browsing or else Browser_Window /= 0 then
      return;
   end if;
   case Part is
      when Crumb_Part | Back_Part | Forward_Part | Up_Part => Navigate;
      when Name_Head | Modified_Head | Size_Head =>
         Viewer_Chooser.Sort_By (Folder, (if Part = Name_Head then Viewer_Chooser.By_Name
                                          elsif Part = Size_Head then Viewer_Chooser.By_Size
                                          else Viewer_Chooser.By_Modified));
      when Cancel_Part => Choosing := False;
      when Open_Part => Open_Chosen;
      when Entry_Part => Open_Row;
      when Panel_Part | Name_Field => null;
   end case;
end Chooser_Press;
