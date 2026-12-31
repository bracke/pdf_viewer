with Hostkit.Printing;
with Viewer_Print_Layout;
separate (Viewer_Desktop.Show.Handle_Dialog)
procedure Print_Key is
   T : View renames Tabs (Current);
   Rows : constant := 10;
   package Layout renames Viewer_Print_Layout;
   --  The next or previous value of an enumeration, round.
   generic
      type Value is (<>);
   function Step (Item : Value; Forward : Boolean) return Value;
   function Step (Item : Value; Forward : Boolean) return Value is
     (if Forward then (if Item = Value'Last then Value'First else Value'Succ (Item))
      else (if Item = Value'First then Value'Last else Value'Pred (Item)));
   function Next_Paper is new Step (Hostkit.Printing.Paper_Size);
   function Next_Orientation is new Step (Hostkit.Printing.Paper_Orientation);
   --  The next or previous count of pages a sheet.
   function Next_Count (Forward : Boolean) return Positive is
      Here : Natural := 0;
   begin
      for I in Layout.Per_Sheet_Choices'Range loop
         if Layout.Per_Sheet_Choices (I) = Print_Choice.Per_Sheet then
            Here := I;
         end if;
      end loop;
      return Layout.Per_Sheet_Choices
        (if Here = 0 then Layout.Per_Sheet_Choices'First
         elsif Forward then (if Here = Layout.Per_Sheet_Choices'Last then Layout.Per_Sheet_Choices'First else Here + 1)
         else (if Here = Layout.Per_Sheet_Choices'First then Layout.Per_Sheet_Choices'Last else Here - 1));
   end Next_Count;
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
         when 6 => Print_Choice.Paper := Next_Paper (Print_Choice.Paper, Forward);
         when 7 => Print_Choice.Orientation := Next_Orientation (Print_Choice.Orientation, Forward);
         when 8 => Print_Choice.Actual_Size := not Print_Choice.Actual_Size;
         when 9 => Print_Choice.Per_Sheet := Next_Count (Forward);
         when 10 => Print_Choice.Booklet := not Print_Choice.Booklet;
         when others => null;
      end case;
      --  A changed layout starts the preview on the first sheet side again.
      Print_Sheet := 1;
   end Change;
   procedure Send_Job is
   begin
      Print_Choice.Pages := To_Unbounded_String (Input_Value);
      Pending_Write := (Kind => Print_Job, Slot => T.Slot, Fills => Fill_List (T), Source => T.Source,
                        Target => To_Unbounded_String (Ada.Directories.Simple_Name (To_String (T.Source))),
                        Data => States (T.Slot).Data, Permitted => Allowed (App, T.Id, Print_Pages),
                        Job => Print_Choice, Layers => Viewer_Layers.Choices (T.Layers), others => <>);
      Queued := True;
      Message := To_Unbounded_String (Text ("print_sending"));
      Finish;
   end Send_Job;
   --  A click, as on Files' dialog: a step button changes its row, a row's value chooses it, and Print, Cancel and
   --  the close button do what Enter and Esc do.
   procedure Click is
      P : constant Print_Places := Print_Places_Now;
      Pointer_X : constant Integer := Integer (Long_Float (E.X) * Scale);
      X : constant Integer := (if RTL then Width - Pointer_X - 1 else Pointer_X);
      Y : constant Integer := Integer (Long_Float (E.Y) * Scale);
      function Hit (B : Box) return Boolean is
        (B.Width > 0 and then B.Height > 0 and then X in B.X .. B.X + B.Width - 1
         and then Y in B.Y .. B.Y + B.Height - 1);
   begin
      if Hit (P.Cancel) or else (P.Close.Visible and then Hit ((P.Close.X, P.Close.Y, P.Close.Width, P.Close.Height)))
      then
         Leave_Dialog;
      elsif Hit (P.Print) then
         Send_Job;
      else
         for I in P.Rows'Range loop
            if Hit (P.Rows (I).Back) or else Hit (P.Rows (I).Forward) then
               Print_Row := I;
               Change (Hit (P.Rows (I).Forward));
               return;
            elsif Hit (P.Rows (I).Label) or else Hit (P.Rows (I).Value) then
               Print_Row := I;
               return;
            end if;
         end loop;
      end if;
   end Click;
begin
   if E.Click then
      Click;
   elsif Key = K.Escape then
      Leave_Dialog;
   elsif Key = K.Up then
      Print_Row := (if Print_Row > 1 then Print_Row - 1 else Rows);
   elsif Key = K.Down or else Key = K.Tab then
      Print_Row := Print_Row mod Rows + 1;
   elsif Key = K.Left or else Key = K.Right then
      Change (Key = K.Right);
   elsif Key = K.Page_Down then
      --  Drawing keeps it within the job's sheet sides.
      Print_Sheet := Print_Sheet + 1;
   elsif Key = K.Page_Up then
      Print_Sheet := Positive'Max (1, Print_Sheet - 1);
   elsif Key = K.Enter then
      Send_Job;
   elsif Print_Row = 2 then
      --  The page list, as for a new PDF of pages: numbers, ranges and commas.
      Edit (Field, E, 256);
   elsif E.Char = ' ' then
      Change (True);
   end if;
end Print_Key;
