separate (Viewer_Desktop.Show.Handle_Dialog)
procedure Print_Key is
   T : View renames Tabs (Current);
   Rows : constant := 5;
   --  The next or previous printer found; the system's default when there are none.
   procedure Next_Printer (Forward : Boolean) is
      Index : constant Natural := Printer_Names.Find_Index (Print_Choice.Printer);
      Count : constant Natural := Natural (Printer_Names.Length);
   begin
      if Count > 0 then
         Print_Choice.Printer := Printer_Names
           (if Index = 0 then 1 elsif Forward then Index mod Count + 1 else (Index + Count - 2) mod Count + 1);
      end if;
   end Next_Printer;
   procedure Change (Forward : Boolean) is
   begin
      case Print_Row is
         when 1 => Next_Printer (Forward);
         when 3 =>
            Print_Choice.Copies :=
              (if Forward then Positive'Min (Print_Choice.Copies + 1, Viewer_Printing.Most_Copies)
               else Positive'Max (Print_Choice.Copies - 1, 1));
         when 4 => Print_Choice.Two_Sided := not Print_Choice.Two_Sided;
         when 5 => Print_Choice.Marks := not Print_Choice.Marks;
         when others => null;
      end case;
   end Change;
begin
   if Key = K.Escape then
      Leave_Dialog;
   elsif Key = K.Up then
      Print_Row := (if Print_Row > 1 then Print_Row - 1 else Rows);
   elsif Key = K.Down or else Key = K.Tab then
      Print_Row := Print_Row mod Rows + 1;
   elsif Key = K.Left or else Key = K.Right then
      Change (Key = K.Right);
   elsif Key = K.Enter then
      Print_Choice.Pages := To_Unbounded_String (Input_Value);
      Pending_Write := (Kind => Print_Job, Slot => T.Slot, Fills => Fill_List (T), Source => T.Source,
                        Target => To_Unbounded_String (Ada.Directories.Simple_Name (To_String (T.Source))),
                        Data => States (T.Slot).Data, Permitted => Allowed (App, T.Id, Print_Pages),
                        Job => Print_Choice, others => <>);
      Queued := True;
      Message := To_Unbounded_String (Text ("print_sending"));
      Finish;
   elsif Print_Row = 2 then
      --  The page list, as for a new PDF of pages: numbers, ranges and commas.
      Edit (Field, E, 256);
   elsif E.Char = ' ' then
      Change (True);
   end if;
end Print_Key;
