with Pdflib.Page_Copies.Redactions;
with Pdflib.Security;
with Pdflib.Testing.Encryptor;
with Pdflib.Testing.Writer;
with Viewer_Compactions;
with Viewer_Redactions;
separate (State_Checks)
--  New documents written from an encrypted one (pdflib D60): each asks for the document's password, keeps its
--  protection with the same opening password, its permissions and an owner password nobody knows, and is
--  refused when the permissions forbid the change; with the owner password everything is allowed and the copy
--  opens with it. A copy with new passwords, and one without, change the protection only with owner access.
procedure Check_Encrypted_Writes is
   package Enc renames Pdflib.Testing.Encryptor;
   ID : constant String := "0123456789abcdef";
   Fonts : constant String := Root & "share/fonts/urw-base35";
   Free_Path : constant String := Temp & "/encrypted-free.pdf";
   Bound_Path : constant String := Temp & "/encrypted-bound.pdf";
   Out_Path : constant String := Temp & "/encrypted-out.pdf";

   function Text_Of (Data : Pdflib.Byte_Array) return String is ([for B of Data => Character'Val (B)]);

   --  Two pages, 200 and 300 wide, encrypted with AESV2 for the user password "u" and the owner password
   --  "owner", allowing what P allows.
   function Encrypted (P : Long_Long_Integer) return String is
      E : constant Enc.Encryption := Enc.Make ((P => P, others => <>), "u", "owner", ID);
      W : Pdflib.Testing.Writer.Writer;
   begin
      W.Header;
      W.Object (1, "<< /Type /Catalog /Pages 2 0 R >>");
      W.Object (2, "<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>");
      W.Object (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 100] >>");
      W.Object (4, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 100] >>");
      W.Object (5, Enc.Dictionary (E));
      W.Classic_Xref ("<< /Size 6 /Root 1 0 R /Encrypt 5 0 R /ID [" & Enc.Hex (ID) & " " & Enc.Hex (ID) & "] >>");
      return Text_Of (W.Bytes);
   end Encrypted;

   --  Hold Text in Holder, as the password dialogs do.
   procedure Hold (Holder : in out Viewer_Copies.Key_Holder; Text : String) is
      Key : S.Secret;
      Accepted : Boolean;
   begin
      Key.Set (Text, Accepted);
      Holder.Hold (Key);
   end Hold;

   --  Out_Path opened with Password: what opening gave, and its encryption and pages when it opened.
   procedure Open_Out (Password : String; Result : out Pdflib.Status; Info : out Pdflib.Security.Security_Info;
                       Pages : out Natural) is
      Doc : Pdflib.Documents.Document;
   begin
      Pdflib.Documents.Open_File (Doc, Out_Path, Pdflib.Limits.Default_Profile, Result, Password => Password,
                                  Repair => False);
      Info := (others => <>);
      Pages := 0;
      if Result = Pdflib.Success then
         Info := Pdflib.Security.Info (Doc);
         Pages := Pdflib.Pages.Count (Doc);
         Doc.Close;
      end if;
   end Open_Out;

   --  What opening Out_Path with Password gives.
   function Opens (Password : String) return Pdflib.Status is
      Result : Pdflib.Status;
      Info : Pdflib.Security.Security_Info;
      Pages : Natural;
   begin
      Open_Out (Password, Result, Info, Pages);
      return Result;
   end Opens;

   --  Out_Path's encryption, opened with Password, which must open it.
   function Info_Of (Password : String) return Pdflib.Security.Security_Info is
      Result : Pdflib.Status;
      Info : Pdflib.Security.Security_Info;
      Pages : Natural;
   begin
      Open_Out (Password, Result, Info, Pages);
      Assert (Result = Pdflib.Success, "the copy opens with """ & Password & """: " & Result'Image);
      return Info;
   end Info_Of;

   --  Every permission but modifying (bit 4) and assembling (bit 11).
   Bound_P : constant Long_Long_Integer := -4 - 8 - 1_024;
   Free, Bound : Snapshot;
   Pages : Pdflib.Page_Copies.Choice_Vectors.Vector;
   Areas : Pdflib.Page_Copies.Redactions.Area_Vectors.Vector;
   Result : Pdflib.Status;
   Info : Pdflib.Security.Security_Info;
   Count : Natural;
begin
   Assert (F.Write (Free_Path, Encrypted (-4)) and then F.Write (Bound_Path, Encrypted (Bound_P)),
           "encrypted fixtures");
   Free := Inspect_Locked (Free_Path, "u");
   Bound := Inspect_Locked (Bound_Path, "u");
   Pages.Append (Pdflib.Page_Copies.Page_Choice'(Page => 2, others => <>));
   Pages.Append (Pdflib.Page_Copies.Page_Choice'(Page => 1, others => <>));
   Viewer_Copies.Save_Key.Drop;
   --  Arranged pages: the password is asked for, then the copy keeps the protection.
   Assert (Viewer_Page_Copies.Save (Store, Free, Free_Path, "", Out_Path, Pages, True) = Needs_Password,
           "arranging asks for the password");
   Hold (Viewer_Copies.Save_Key, "u");
   Assert (Viewer_Page_Copies.Save (Store, Free, Free_Path, "", Out_Path, Pages, True) = Ready,
           "arranged pages of an encrypted document");
   Assert (Opens ("") = Pdflib.Password_Required, "the arranged copy needs a password");
   Open_Out ("u", Result, Info, Count);
   Assert (Result = Pdflib.Success and then Count = 2 and then Info.Encrypted and then Info.Revision = 6
           and then not Info.Owner_Access, "it opens with the same password, AES-256, without owner access");
   Assert (Opens ("owner") = Pdflib.Password_Required, "the old owner password does not open it");
   --  The permissions follow, and forbid what they forbid.
   Hold (Viewer_Copies.Save_Key, "u");
   Assert (Viewer_Page_Copies.Save (Store, Bound, Bound_Path, "", Out_Path, Pages, True) = Refused,
           "arranging refused when assembling is not allowed");
   Hold (Viewer_Copies.Save_Key, "owner");
   Assert (Viewer_Page_Copies.Save (Store, Bound, Bound_Path, "", Out_Path, Pages, True) = Ready,
           "the owner password allows it");
   Info := Info_Of ("owner");
   Assert (Info.Owner_Access and then not Info.Allowed.Assemble and then not Info.Allowed.Modify,
           "with the owner password the copy opens with owner access and the same permissions");
   Hold (Viewer_Copies.Save_Key, "u");
   Assert (Viewer_Compactions.Save (Store, Bound, Bound_Path, Out_Path, Fonts, True, True) = Ready,
           "a smaller copy changes nothing the permissions guard");
   Info := Info_Of ("u");
   Assert (not Info.Owner_Access and then Info.Allowed.Print and then not Info.Allowed.Assemble
           and then not Info.Allowed.Modify, "the smaller copy keeps the permissions");
   Areas.Append (Pdflib.Page_Copies.Redactions.Area'(Page => 1, Box => ((10.0, 10.0), (60.0, 60.0))));
   Hold (Viewer_Copies.Save_Key, "u");
   Assert (Viewer_Redactions.Save (Store, Bound, Bound_Path, Out_Path, Fonts, Areas, True) = Refused,
           "redaction refused when changing is not allowed");
   Hold (Viewer_Copies.Save_Key, "u");
   Assert (Viewer_Redactions.Save (Store, Free, Free_Path, Out_Path, Fonts, Areas, True) = Ready,
           "a redacted copy of an encrypted document");
   Assert (Opens ("u") = Pdflib.Success and then Opens ("") = Pdflib.Password_Required, "it keeps the password");
   Hold (Viewer_Copies.Save_Key, "u");
   Assert (Viewer_Page_Files.Save_Page (Store, Free, Free_Path, Temp & "/encrypted-page.png", 1, True, True)
           = Ready, "a page image of an encrypted document");
   Hold (Viewer_Copies.Save_Key, "u");
   Assert (Viewer_Page_Copies.Save_In_Place
             (Store, Free, Free_Path, Pages, Pdflib.Page_Copies.Choice_Vectors.Empty_Vector,
              Viewer_Outline_Edits.Item_Vectors.Empty_Vector, False) = Refused,
           "pages are not rewritten into an encrypted file");
   Viewer_Copies.Save_Key.Drop;
   --  New passwords: for a plain document, then for an encrypted one, which needs the owner password.
   Assert (Viewer_Page_Copies.Save_Protected (Store, Inspect (Original), Original, Out_Path, True, False) = Refused,
           "no new password, no protected copy");
   Hold (Viewer_Copies.New_Key, "new");
   Hold (Viewer_Copies.New_Owner_Key, "boss");
   Assert (Viewer_Page_Copies.Save_Protected (Store, Inspect (Original), Original, Out_Path, True, False) = Ready,
           "a protected copy of a plain document");
   Assert (Opens ("") = Pdflib.Password_Required, "it needs its password");
   Info := Info_Of ("new");
   Assert (not Info.Owner_Access and then Info.Allowed.Print and then Info.Allowed.Fill_Forms
           and then not Info.Allowed.Copy and then not Info.Allowed.Modify and then not Info.Allowed.Assemble,
           "the opening password prints and fills in, and does not copy, change or assemble");
   Assert (Info_Of ("boss").Owner_Access, "the permissions password gives owner access");
   Hold (Viewer_Copies.New_Key, "new");
   Assert (Viewer_Page_Copies.Save_Protected (Store, Free, Free_Path, Out_Path, True, False) = Needs_Password,
           "a new password for an encrypted document asks for its own");
   Assert (Viewer_Copies.New_Key.Is_Held and then not Viewer_Copies.New_Owner_Key.Is_Held,
           "the new password is kept for the write that follows");
   Hold (Viewer_Copies.Save_Key, "u");
   Assert (Viewer_Page_Copies.Save_Protected (Store, Free, Free_Path, Out_Path, True, False) = Refused,
           "the user password does not change the protection");
   Hold (Viewer_Copies.New_Key, "new");
   Hold (Viewer_Copies.Save_Key, "owner");
   Assert (Viewer_Page_Copies.Save_Protected (Store, Free, Free_Path, Out_Path, True, False) = Ready,
           "the owner password does");
   Info := Info_Of ("new");
   Assert (Info.Owner_Access and then Info.Allowed.Copy, "with no permissions password the new one does everything");
   --  Without a password.
   Hold (Viewer_Copies.Save_Key, "u");
   Assert (Viewer_Page_Copies.Save_Protected (Store, Free, Free_Path, Out_Path, True, True) = Refused,
           "the user password does not remove the protection");
   Hold (Viewer_Copies.Save_Key, "owner");
   Assert (Viewer_Page_Copies.Save_Protected (Store, Free, Free_Path, Out_Path, True, True) = Ready,
           "the owner password does");
   Open_Out ("", Result, Info, Count);
   Assert (Result = Pdflib.Success and then not Info.Encrypted and then Count = 2,
           "the copy opens without a password and is not encrypted");
   Viewer_Copies.Save_Key.Drop;
end Check_Encrypted_Writes;
