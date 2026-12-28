with GNAT.OS_Lib;
with Viewer_Signing;
separate (State_Checks)
--  Key files signing cannot use are refused, not reported as a failed export: one byte over the cap, which is
--  not read at all, and one the viewer may not read.
procedure Check_Key_Files is
   Big : constant String := Temp & "/large.p12";
   Hidden : constant String := Temp & "/hidden.p12";
   Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector;
   Source : constant Snapshot := Inspect (Original);
   --  Holds a password for the next signature, as the password dialog does.
   procedure Lend is
      Key : Viewer_Sessions.Secret;
      Accepted : Boolean;
   begin
      Viewer_Sessions.Set (Key, "secret", Accepted);
      Assert (Accepted, "password held");
      Viewer_Copies.Save_Key.Hold (Key);
   end Lend;
begin
   Assert (F.Write (Big, [1 .. Viewer_Signing.Largest_Key_File + 1 => 'x']), "large key file");
   Lend;
   Assert (Viewer_Signing.Save (Store, Source, Original, Big, Temp & "/signed-large.pdf", False, Fills) = Refused,
           "key file over the cap");
   Assert (F.Write (Hidden, "x"), "hidden key file");
   GNAT.OS_Lib.Set_Non_Readable (Hidden);
   Lend;
   Assert (Viewer_Signing.Save (Store, Source, Original, Hidden, Temp & "/signed-hidden.pdf", False, Fills)
           = Refused, "unreadable key file");
   GNAT.OS_Lib.Set_Readable (Hidden);
   Viewer_Copies.Save_Key.Drop;
end Check_Key_Files;
