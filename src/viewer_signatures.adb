with Ada.Strings.Fixed;
with Pdflib.Diagnostics;
with Viewer_Details;

package body Viewer_Signatures is
   use Ada.Strings.Unbounded;
   use Pdflib.Signatures;
   use type Pdflib.Status;

   function Judge (Info : Signature_Info) return Verdict is
   begin
      if Info.Integrity in Unsupported or else (Info.Kind /= Document_Timestamp and then Info.Format = Unknown_Format)
      then
         return Not_Checked;
      elsif Info.Integrity /= Intact or else Info.Modifications = Not_Permitted or else Info.Revocation = Revoked then
         return Invalid;
      elsif Info.Trust = Trusted then
         return Valid;
      end if;
      return Unverified_Signer;
   end Judge;

   function Image (Date : Pdflib.Metadata.Date_Value) return String is
      function Two (N : Natural) return String is
        (Ada.Strings.Fixed.Tail (Ada.Strings.Fixed.Trim (N'Image, Ada.Strings.Left), 2, '0'));
   begin
      if not Date.Present or else not Date.Valid or else Date.Year = 0 then
         return "";
      end if;
      return Ada.Strings.Fixed.Tail (Ada.Strings.Fixed.Trim (Date.Year'Image, Ada.Strings.Left), 4, '0') & "-"
        & Two (Date.Month) & "-" & Two (Date.Day) & " " & Two (Date.Hour) & ":" & Two (Date.Minute);
   end Image;

   procedure Read
     (Doc : Pdflib.Documents.Document; Cancel : Pdflib.Cancellation.Token_Access; Anchors : Anchor_Lists.Vector;
      Value : out Lists.Vector; Partial : out Boolean)
   is
      Found : Signature_List;
      Log : Pdflib.Diagnostics.Diagnostic_List;
      Code : Pdflib.Status;
      Trust : Trust_Store := Empty_Store;
   begin
      Value.Clear;
      for DER of Anchors loop
         Trust.Add_Trust_Anchor (DER, Code);
      end loop;
      Get_Signatures (Doc, Trust, (others => <>), Found, Log, Code, Cancel);
      Partial := Code /= Pdflib.Success or else Found.Length > Most_Signatures;
      if Code /= Pdflib.Success then
         return;
      end if;
      for I in 1 .. Natural'Min (Found.Length, Most_Signatures) loop
         declare
            Info : constant Signature_Info := Found.Element (I);
         begin
            Value.Append
              (Summary'(Kind => Info.Kind, Result => Judge (Info),
                        Changed_Later => Info.Later_Revisions > 0 and then Info.Modifications = Permitted,
                        Weak => Info.Weak,
                        Unrevoked_Unknown => Info.Trust = Trusted and then Info.Revocation = Unknown,
                        Field => Viewer_Details.Safe (Info.Field_Name),
                        Signer => Viewer_Details.Safe (Info.Signer), Reason => Viewer_Details.Safe (Info.Reason),
                        Time => To_Unbounded_String (Image (Info.Signing_Time))));
         end;
      end loop;
   end Read;
end Viewer_Signatures;
