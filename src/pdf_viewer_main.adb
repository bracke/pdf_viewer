with Viewer_Chooser;
with Ada.Command_Line; use Ada.Command_Line;
with Pdf_Viewer; use Pdf_Viewer;
procedure Pdf_Viewer_Main is
   Action : constant Command :=
     (if Argument_Count = 0 or else (Argument (1)'Length > 0 and then Argument (1) (1) /= '-')
      then Desktop else Parse (Argument (1)));
   Files : Viewer_Chooser.Paths.Vector;
   Code : Natural := 0;
   --  pdf_viewer --forward LINE:FILE DOCUMENT opens DOCUMENT at a source line.
   function Forward_Search return Boolean is
   begin
      if Argument_Count /= 3 or else Argument (1) /= "--forward" or else Argument (3)'Length = 0
        or else Argument (3) (1) = '-'
      then
         return False;
      end if;
      Files.Append (Argument (3));
      Code := Run (Desktop, Files => Files, Forward => Argument (2));
      return True;
   end Forward_Search;
   procedure Check_Paths is
   begin
      for I in 2 .. Argument_Count loop
         if Argument (I)'Length = 0 or else Argument (I) (1) = '-' then
            Code := Run (Invalid);
            exit;
         end if;
         Code := Natural'Max (Code, Run (Action, Argument (I)));
      end loop;
   end Check_Paths;

begin
   if Forward_Search then
      null;
   elsif Action in Desktop | Headless | Live then
      for I in (if Action = Desktop then 1 else 2) .. Argument_Count loop
         if Argument (I)'Length = 0 or else Argument (I) (1) = '-' or else Files.Last_Index = 32 then
            Set_Exit_Status (Exit_Status (Run (Invalid)));
            return;
         end if;
         Files.Append (Argument (I));
      end loop;
      Code := Run (Action, Files => Files);
   elsif Action in Check | Check_Repair and then Argument_Count >= 2 then
      Check_Paths;
   else
      Code := Run (if Argument_Count > 1 or else Action in Check | Check_Repair then Invalid else Action);
   end if;
   Set_Exit_Status (Exit_Status (Code));
end Pdf_Viewer_Main;
