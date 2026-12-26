with Ada.Containers.Indefinite_Ordered_Sets;
with Ada.Strings.Fixed;
with Pdflib.Diagnostics;
with Truststores;
with Viewer_Details;
with Viewer_Trust;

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

   protected System_Cache is
      function Loaded return Boolean;
      procedure Keep (Found : Anchor_Lists.Vector);
      function Value return Anchor_Lists.Vector;
   private
      Done : Boolean := False;
      Kept : Anchor_Lists.Vector;
   end System_Cache;

   protected body System_Cache is
      function Loaded return Boolean is (Done);
      procedure Keep (Found : Anchor_Lists.Vector) is
      begin
         Kept := Found;
         Done := True;
      end Keep;
      function Value return Anchor_Lists.Vector is (Kept);
   end System_Cache;

   function System_Anchors return Anchor_Lists.Vector is
      Found : Anchor_Lists.Vector;
   begin
      if not System_Cache.Loaded then
         --  Read outside the protected object: it is file work. Two tasks may both read it once.
         if not Viewer_Trust.Decode (To_String (Truststores.System_Anchors), Found) then
            Found.Clear;
         end if;
         System_Cache.Keep (Found);
      end if;
      return System_Cache.Value;
   end System_Anchors;

   procedure Read
     (Doc : Pdflib.Documents.Document; Cancel : Pdflib.Cancellation.Token_Access; Anchors : Anchor_Lists.Vector;
      Value : out Lists.Vector; Partial : out Boolean; System_Trust : Boolean := False; Fetch : Fetcher := null)
   is
      package URL_Sets is new Ada.Containers.Indefinite_Ordered_Sets (String);
      Found : Signature_List;
      Log : Pdflib.Diagnostics.Diagnostic_List;
      Code : Pdflib.Status;
      Trust : Trust_Store := Empty_Store;
      Asked : URL_Sets.Set;
      Fetched : Boolean := False;
      Kept_Bytes : Natural := 0;
      --  Which signatures had revocation sources before fetching.
      Wanted : array (1 .. Most_Signatures) of Boolean := [others => False];

      --  Fetch each source of each trusted signer whose revocation is unknown, and keep what came back.
      procedure Go_Online is
      begin
         for I in 1 .. Natural'Min (Found.Length, Most_Signatures) loop
            Wanted (I) := not Found.Element (I).Revocation_Sources.Is_Empty;
            for Source of Found.Element (I).Revocation_Sources loop
               declare
                  URL : constant String := To_String (Source.URL);
               begin
                  if not Asked.Contains (URL) and then Natural (Asked.Length) < Most_Fetches then
                     Asked.Insert (URL);
                     declare
                        Data : constant Pdflib.Byte_Array := Fetch (Source);
                     begin
                        if Data'Length > 0 and then Data'Length <= Most_Fetched_Bytes - Kept_Bytes then
                           Kept_Bytes := Kept_Bytes + Data'Length;
                           if Source.Kind = OCSP_Source then
                              Trust.Add_OCSP_Response (Data, Code);
                           else
                              Trust.Add_CRL (Data, Code);
                           end if;
                           Fetched := Fetched or else Code = Pdflib.Success;
                        end if;
                     end;
                  end if;
               end;
            end loop;
         end loop;
      end Go_Online;
   begin
      Value.Clear;
      for DER of Anchors loop
         Trust.Add_Trust_Anchor (DER, Code);
      end loop;
      if System_Trust then
         for DER of System_Anchors loop
            Trust.Add_Trust_Anchor (DER, Code);
         end loop;
      end if;
      Get_Signatures (Doc, Trust, (others => <>), Found, Log, Code, Cancel);
      if Code = Pdflib.Success and then Fetch /= null then
         Go_Online;
         if Fetched then
            Get_Signatures (Doc, Trust, (others => <>), Found, Log, Code, Cancel);
         end if;
      end if;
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
                        Checked_Online => Fetched and then Wanted (I) and then Info.Revocation /= Unknown,
                        Field => Viewer_Details.Safe (Info.Field_Name),
                        Signer => Viewer_Details.Safe (Info.Signer), Reason => Viewer_Details.Safe (Info.Reason),
                        Time => To_Unbounded_String (Image (Info.Signing_Time))));
         end;
      end loop;
   end Read;
end Viewer_Signatures;
