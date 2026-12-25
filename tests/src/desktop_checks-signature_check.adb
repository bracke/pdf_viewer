separate (Desktop_Checks)
procedure Signature_Check is
   Path : constant String := Ada.Directories.Full_Name (".") & "/signed-" & Viewer_Files.Random_ID & ".pdf";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage : Natural := 0;
   W : Pdflib.Testing.Writer.Writer;
   Trusted_Folder : constant String := Ada.Directories.Full_Name (".") & "/trusted-" & Viewer_Files.Random_ID;
   Expect_Valid : Boolean := False;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   function Shows (Value : String) return Boolean is
     (for some N of Tree => Ada.Strings.Unbounded.Index (N.Name, Value) > 0);
   procedure Inspect_Signed
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 2_000, "bounded signature check" & Stage'Image);
      if Stage = 0 and then Shows (Text ("signatures_found")) then
         Send.Key := K.F4;
         Stage := 2;
      elsif Stage = 2
        and then Shows (Text (if Expect_Valid then "signature_valid" else "signature_unverified")
                        & "  Pdflib Test Signer  2027-")
      then
         Stage := 3;
         Send.Stop := True;
      end if;
   end Inspect_Signed;
begin
   Pdflib.Testing.Signing.Base (W);
   Pdflib.Testing.Signing.Sign (W, 5, 10);
   declare
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Path);
      Pdflib.Byte_Array'Write (Stream (Output), Pdflib.Testing.Writer.Bytes (W));
      Close (Output);
   end;
   Inputs.Append (Path);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Signed'Access,
                                Observe_Tree => Capture'Access) and then Stage = 3,
           "signature in Details" & Stage'Image);
   --  With the test root trusted in the state folder the same signature is valid.
   declare
      Store : Viewer_Files.Owner;
      Anchors : Viewer_Signatures.Anchor_Lists.Vector;
      use type Viewer_State.Outcome;
   begin
      Assert (Viewer_Files.Acquire (Store, Trusted_Folder)
              and then Viewer_Files.Write (Trusted_Folder & "/root.der",
                                           [for B of Pdflib.Testing.Signing.Certificate (Pdflib.Testing.Signing.Root)
                                              => Character'Val (B)])
              and then Viewer_Trust.Add (Store, Trusted_Folder & "/root.der", Anchors) = Viewer_State.Ready,
              "trusted root in the state folder");
   end;
   Stage := 0;
   Index := 0;
   Expect_Valid := True;
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Signed'Access, Trusted_Folder,
                                Observe_Tree => Capture'Access) and then Stage = 3,
           "valid signature in Details" & Stage'Image);
   Ada.Directories.Delete_Tree (Trusted_Folder);
   Ada.Directories.Delete_File (Path);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary signed document and propagate.
      if Ada.Directories.Exists (Path) then
         Ada.Directories.Delete_File (Path);
      end if;
      if Ada.Directories.Exists (Trusted_Folder) then
         Ada.Directories.Delete_Tree (Trusted_Folder);
      end if;
      raise;
end Signature_Check;
