with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Ada.Strings.Wide_Wide_Unbounded;
with CryptoLib.Certificates;
with Pdflib.Diagnostics;
with Pdflib.Documents;
with Pdflib.Limits;
with Pdflib.Signatures;

separate (Desktop_Checks)
procedure Sign_Check is
   use type Guikit.Draw.Accessibility_Role;
   use type CryptoLib.Certificates.Certificate_Status;
   use type Pdflib.Signatures.Integrity_Result;
   use type Pdflib.Signatures.Coverage_Result;
   Folder : constant String := Ada.Directories.Full_Name (".") & "/sign-" & Viewer_Files.Random_ID;
   Source : constant String := Folder & "/page.pdf";
   Key_File : constant String := Folder & "/signer.p12";
   Target : constant String := Folder & "/signed.pdf";
   Password : constant String := "Pa55-signing";
   Inputs : Viewer_Chooser.Paths.Vector;
   Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   Index, Stage, Typed_Count : Natural := 0;
   Masked : Boolean := False;
   procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
   begin
      Tree := Nodes;
   end Capture;
   function Shows (Value : String) return Boolean is
     (for some N of Tree => Ada.Strings.Unbounded.Index (N.Name, Value) > 0);
   function Find (Name : String) return Natural is
   begin
      for I in 1 .. Tree.Last_Index loop
         if Tree (I).Role = Guikit.Draw.Role_Menu_Item and then Ada.Strings.Unbounded.To_String (Tree (I).Name) = Name
           and then Tree (I).Enabled
         then
            return I;
         end if;
      end loop;
      return 0;
   end Find;
   procedure Run (Key : String; Send : in out Viewer_Desktop.Input; Next : Natural) is
   begin
      if not (for some N of Tree => N.Role = Guikit.Draw.Role_Menu_Item) then
         Send.Key := K.F1;
      elsif Find (Text (Key)) = 0 then
         Seek (Tree, Text (Key), Send);
      else
         Send.Activate := Find (Text (Key));
         Stage := Next;
      end if;
   end Run;
   procedure Type_In (Value : String; Send : in out Viewer_Desktop.Input; Next : Natural) is
   begin
      Send.Character_Input := Wide_Wide_Character'Val (Character'Pos (Value (Value'First + Typed_Count)));
      Typed_Count := Typed_Count + 1;
      if Typed_Count = Value'Length then
         Typed_Count := 0;
         Stage := Next;
      end if;
   end Type_In;
   procedure Wait_For (Key : String; Next : Natural) is
   begin
      if Shows (Text (Key)) then
         Stage := Next;
      end if;
   end Wait_For;
   --  The key file, the new PDF and the key file's password, then the signed copy saved.
   procedure Steps (Send : in out Viewer_Desktop.Input) is
   begin
      case Stage is
         when 1 => Run ("sign_copy", Send, 2);
         when 2 => Wait_For ("sign_key_hint", 3);
         when 3 => Type_In (Key_File, Send, 4);
         when 4 =>
            Send.Key := K.Enter;
            Stage := 5;
         when 5 => Wait_For ("sign_target_hint", 6);
         when 6 => Type_In (Target, Send, 7);
         when 7 =>
            Send.Key := K.Enter;
            Stage := 8;
         when 8 => Wait_For ("sign_password", 9);
         when 9 => Type_In (Password, Send, 10);
         when 10 =>
            Masked := not Shows (Password) and then Shows ([1 .. Password'Length => '*']);
            Send.Key := K.Enter;
            Stage := 11;
         when 11 =>
            if Shows (Text ("signed")) and then Ada.Directories.Exists (Target) then
               Send.Stop := True;
               Stage := 12;
            end if;
         when others => null;
      end case;
   end Steps;
   procedure Inspect
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      pragma Unreferenced (Active, Page, Quads, Ink);
   begin
      Index := Index + 1;
      Assert (Index < 3_000, "bounded signing check" & Stage'Image);
      if Stage = 0 then
         if Index > 30 and then Shows (Text ("page") & " 1 / 1") then
            Stage := 1;
         end if;
      else
         Steps (Send);
      end if;
   end Inspect;
   function Page return Pdflib.Byte_Array is
      W : Pdflib.Testing.Writer.Writer;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] >>");
      W.Classic_Xref ("<< /Size 4 /Root 1 0 R >>");
      return W.Bytes;
   end Page;
   procedure Write (Path : String; Data : Pdflib.Byte_Array) is
      use Ada.Streams.Stream_IO;
      Output : File_Type;
   begin
      Create (Output, Out_File, Path);
      Pdflib.Byte_Array'Write (Stream (Output), Data);
      Close (Output);
   end Write;
   function Bytes (Data : String) return Pdflib.Byte_Array is ([for C of Data => Pdflib.Byte (Character'Pos (C))]);
   --  Whether any file under Path holds Value.
   function Holds (Path, Value : String) return Boolean is
      use Ada.Directories;
      Found : Boolean := False;
      procedure Look (Item : Directory_Entry_Type) is
      begin
         if Simple_Name (Item) not in "." | ".." then
            Found := Found or else Holds (Full_Name (Item), Value);
         end if;
      end Look;
   begin
      if not Exists (Path) then
         return False;
      elsif Kind (Path) = Ordinary_File then
         return Ada.Strings.Unbounded.Index (Viewer_Files.Read (Path, 64 * 1_048_576), Value) > 0;
      end if;
      Search (Path, "", Process => Look'Access);
      return Found;
   end Holds;
   Certificate, Private_Key, Bundle : Ada.Strings.Unbounded.Unbounded_String;
begin
   Ada.Directories.Create_Directory (Folder);
   Write (Source, Page);
   Assert (CryptoLib.Certificates.Create_Local_CA ("desktop-signer", Certificate, Private_Key,
                                                   CryptoLib.Certificates.P256_Key) = CryptoLib.Certificates.Ok
           and then CryptoLib.Certificates.Generate_PKCS12
             (Ada.Strings.Unbounded.To_String (Certificate), Ada.Strings.Unbounded.To_String (Private_Key), "signer",
              Password, Bundle, Iterations => 2_048) = CryptoLib.Certificates.Ok,
           "a key file");
   Write (Key_File, Bytes (Ada.Strings.Unbounded.To_String (Bundle)));
   Inputs.Append (Source);
   Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect'Access, Folder & "/state",
                                Observe_Tree => Capture'Access) and then Stage = 12,
           "a signed copy saved" & Stage'Image & Index'Image);
   Assert (Masked, "the password is shown masked");
   declare
      Doc : Pdflib.Documents.Document;
      Result : Pdflib.Status;
      List : Pdflib.Signatures.Signature_List;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Data : constant String := Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Target));
   begin
      Pdflib.Documents.Open_Memory (Doc, Bytes (Data), Pdflib.Limits.Default_Profile, Result, Repair => False);
      Assert (Pdflib."=" (Result, Pdflib.Success), "the signed copy opens " & Result'Image);
      Pdflib.Signatures.Get_Signatures (Doc, Pdflib.Signatures.Empty_Store, (others => <>), List, Messages, Result);
      Assert (Pdflib."=" (Result, Pdflib.Success) and then List.Length = 1, "one signature");
      Assert (List.Element (1).Integrity = Pdflib.Signatures.Intact
              and then List.Element (1).Coverage = Pdflib.Signatures.Whole_Document,
              "intact over the whole copy: " & List.Element (1).Integrity'Image);
      Assert (String'(Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode
                         (Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (List.Element (1).Signer)))
              = "desktop-signer",
              "signed by the key file's certificate");
   end;
   Assert (Ada.Strings.Unbounded.To_String (Viewer_Files.Read (Source)) = [for B of Page => Character'Val (B)],
           "the source is unchanged");
   Assert (not Holds (Folder & "/state", Password), "the password is in no file the viewer kept");
   Ada.Directories.Delete_Tree (Folder);
exception
   when others =>  --  AQ: audited exception boundary. Remove the temporary folder and propagate.
      if Ada.Directories.Exists (Folder) then
         Ada.Directories.Delete_Tree (Folder);
      end if;
      raise;
end Sign_Check;
