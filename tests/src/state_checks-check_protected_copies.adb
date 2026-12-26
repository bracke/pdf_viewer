with Pdflib.Testing.Encryptor;
with Pdflib.Testing.Writer;
separate (State_Checks)
--  An encrypted document with an empty user password saves as it is; one with a password asks for it,
--  uses it once and keeps nothing; a repaired one, even with its page tree rebuilt, saves a copy that opens
--  without repair.
procedure Check_Protected_Copies is
   package Enc renames Pdflib.Testing.Encryptor;
   ID : constant String := "0123456789abcdef";
   Note : constant Mark := (Kind => Viewer_State.Note, Page => 1, Anchor => (20.0, 30.0),
                            Body_Text => To_Unbounded_String ("kept note"), others => <>);

   function Text_Of (Data : Pdflib.Byte_Array) return String is ([for B of Data => Character'Val (B)]);

   --  One page, encrypted with AESV2 and the user password User.
   function Encrypted (User : String) return String is
      E : constant Enc.Encryption := Enc.Make ((others => <>), User, "owner", ID);
      W : Pdflib.Testing.Writer.Writer;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 100] >>");
      W.Object (4, Enc.Dictionary (E));
      W.Classic_Xref ("<< /Size 5 /Root 1 0 R /Encrypt 4 0 R /ID [" & Enc.Hex (ID) & " " & Enc.Hex (ID) & "] >>");
      return Text_Of (W.Bytes);
   end Encrypted;

   --  One page behind a startxref that points nowhere.
   function Broken return String is
      W : Pdflib.Testing.Writer.Writer;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 100] >>");
      W.Raw ("trailer" & ASCII.LF & "<< /Size 4 /Root 1 0 R >>" & ASCII.LF & "startxref" & ASCII.LF & "0"
             & ASCII.LF & "%%EOF" & ASCII.LF);
      return Text_Of (W.Bytes);
   end Broken;

   --  One page whose catalog names a missing tree, so repair rebuilds the page list from it (pdflib D53).
   function Loose return String is
      W : Pdflib.Testing.Writer.Writer;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 5 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 100] >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R >>");
      W.Classic_Xref ("<< /Size 4 /Root 1 0 R >>");
      return Text_Of (W.Bytes);
   end Loose;

   --  The notes of page 1 of Path, opened without repair.
   function Notes (Path : String; Password : String := "") return Natural is
      Doc : Pdflib.Documents.Document;
      List : Pdflib.Annotations.Annotation_List;
      Log : Pdflib.Diagnostics.Diagnostic_List;
   begin
      Pdflib.Documents.Open_File (Doc, Path, Pdflib.Limits.Default_Profile, Code, Password => Password,
                                  Repair => False);
      Assert (Code = Pdflib.Success and then not Doc.Was_Repaired, "open " & Path & Code'Image);
      Pdflib.Annotations.Get_Annotations (Doc, 1, List, Log, Code);
      return List.Length;
   end Notes;

   Open_Path : constant String := Temp & "/open-encrypted.pdf";
   Locked_Path : constant String := Temp & "/locked.pdf";
   Broken_Path : constant String := Temp & "/broken.pdf";
   Loose_Path : constant String := Temp & "/loose.pdf";
   Copy : constant String := Temp & "/protected-copy.pdf";
   Marked : Snapshot;
begin
   Assert (F.Write (Open_Path, Encrypted ("")) and then F.Write (Locked_Path, Encrypted ("u"))
           and then F.Write (Broken_Path, Broken) and then F.Write (Loose_Path, Loose), "protected fixtures");
   --  Encrypted, empty user password: no password is asked for.
   Marked := Inspect (Open_Path);
   Assert (Marked.Encrypted and then Put (Marked, Note), "encrypted state");
   Assert (Viewer_Copies.Save (Store, Marked, Open_Path, Copy, True, True) = Ready, "encrypted copy");
   Assert (Notes (Copy) = 1, "the note in the encrypted copy");
   --  A user password: asked for, used once, wrong ones asked for again.
   Marked := Inspect_Locked (Locked_Path, "u");
   Assert (Put (Marked, Note), "locked state");
   Assert (Viewer_Copies.Save (Store, Marked, Locked_Path, Copy, True, True) = Needs_Password, "asks");
   Hold_Key ("wrong");
   Assert (Viewer_Copies.Save (Store, Marked, Locked_Path, Copy, True, True) = Needs_Password, "wrong password");
   Hold_Key ("u");
   Assert (Viewer_Copies.Save (Store, Marked, Locked_Path, Copy, True, True) = Ready, "with the password");
   Assert (Notes (Copy, "u") = 1, "the note in the locked copy");
   Assert (Viewer_Copies.Save (Store, Marked, Locked_Path, Copy, True, True) = Needs_Password,
           "the password is not kept");
   Hold_Key ("u");
   Viewer_Copies.Save_Key.Drop;
   Assert (Viewer_Copies.Save (Store, Marked, Locked_Path, Copy, True, True) = Needs_Password, "dropped");
   Hold_Key ("u");
   Assert (Viewer_Copies.Save_In_Place (Marked, Locked_Path, True, Copies.Fill_Vectors.Empty_Vector) = Ready,
           "saved into the locked file");
   Assert (Notes (Locked_Path, "u") = 1, "the note in the locked file");
   --  Repaired: the copy opens without repair.
   Marked := Inspect (Broken_Path);
   Assert (Put (Marked, Note), "repaired state");
   Assert (Viewer_Copies.Save (Store, Marked, Broken_Path, Copy, True, True) = Ready, "repaired copy");
   Assert (Notes (Copy) = 1, "the note in the repaired copy");
   --  A rebuilt page tree: the copy has a new one, and the file saved into opens without repair.
   Marked := Inspect (Loose_Path);
   Assert (Marked.Rebuilt and then Put (Marked, Note), "rebuilt state");
   Assert (Viewer_Copies.Save (Store, Marked, Loose_Path, Copy, True, True) = Ready, "rebuilt copy");
   Assert (Notes (Copy) = 1, "the note in the rebuilt copy");
   Assert (Viewer_Copies.Save_In_Place (Marked, Loose_Path, True, Copies.Fill_Vectors.Empty_Vector) = Ready,
           "saved into the rebuilt file");
   Assert (Notes (Loose_Path) = 1, "the rebuilt file mended");
end Check_Protected_Copies;
