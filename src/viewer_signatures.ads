with Ada.Containers.Indefinite_Vectors;
with Ada.Containers.Vectors;
with Pdflib;
with Ada.Strings.Unbounded;
with Pdflib.Cancellation;
with Pdflib.Documents;
with Pdflib.Metadata;
with Pdflib.Signatures;

--  Inert summaries of a document's digital signatures, checked by pdflib: offline,
--  unless the caller hands Read a fetcher for revocation data.
package Viewer_Signatures is
   --  What a signature check comes to, for display.
   --  @enum Valid Unchanged since signing and the signer leads to a trusted certificate.
   --  @enum Unverified_Signer Unchanged since signing, but the signer does not lead to a trusted certificate.
   --  @enum Invalid Altered, changed in a way the signer did not permit, or revoked.
   --  @enum Not_Checked The format or an algorithm is not verified.
   type Verdict is (Valid, Unverified_Signer, Invalid, Not_Checked);
   --  One checked signature.
   --  @field Kind Approval, certification or document time stamp.
   --  @field Result The verdict.
   --  @field Changed_Later Later revisions follow the signed one and are permitted.
   --  @field Weak SHA-1 or a legacy format is used.
   --  @field Unrevoked_Unknown A trusted signer whose certificates no revocation data covers.
   --  @field Checked_Online Revocation data for this signer was fetched online.
   --  @field Field The signature field's name, safe UTF-8.
   --  @field Signer The signer's common name, safe UTF-8.
   --  @field Reason The signer's stated reason, safe UTF-8.
   --  @field Time When it was signed, as YYYY-MM-DD HH:MM, or empty.
   type Summary is record
      Kind : Pdflib.Signatures.Signature_Kind := Pdflib.Signatures.Approval;
      Result : Verdict := Not_Checked;
      Changed_Later, Weak, Unrevoked_Unknown, Checked_Online : Boolean := False;
      Field, Signer, Reason, Time : Ada.Strings.Unbounded.Unbounded_String;
   end record;
   --  Trusted certificates in DER.
   package Anchor_Lists is new Ada.Containers.Indefinite_Vectors (Positive, Pdflib.Byte_Array, Pdflib."=");
   --  Checked signatures in field order.
   package Lists is new Ada.Containers.Vectors (Positive, Summary);
   --  The most signatures read from one document.
   Most_Signatures : constant := 64;
   --  Fetches the CRL or OCSP response at a revocation source; empty when it could not be had.
   type Fetcher is access function (Source : Pdflib.Signatures.Revocation_Source) return Pdflib.Byte_Array;
   --  The most revocation sources fetched for one document, and the most bytes kept from them.
   Most_Fetches : constant := 16;
   Most_Fetched_Bytes : constant := 8 * 1024 * 1024;
   --  The verdict for one pdflib result.
   --  @param Info One validated signature.
   --  @return The verdict.
   function Judge (Info : Pdflib.Signatures.Signature_Info) return Verdict;
   --  A date as YYYY-MM-DD HH:MM in its own time zone, or empty when absent or invalid.
   --  @param Date A PDF date.
   --  @return The text.
   function Image (Date : Pdflib.Metadata.Date_Value) return String;
   --  Check every signature without document actions, trusting Anchors and, when asked, the
   --  certificate authorities this computer trusts. With Fetch, the revocation sources pdflib lists
   --  for trusted signers are fetched, each URL once and at most Most_Fetches, and the signatures are
   --  checked again with what came back.
   --  @param Doc An open document.
   --  @param Cancel Worker cancellation token.
   --  @param Anchors The trusted certificates in DER; without any, no signer is trusted.
   --  @param Value The summaries.
   --  @param Partial A check failed or the list was capped.
   --  @param System_Trust Trust this computer's certificate authorities too.
   --  @param Fetch Fetches revocation data, or null to stay offline.
   procedure Read
     (Doc : Pdflib.Documents.Document; Cancel : Pdflib.Cancellation.Token_Access; Anchors : Anchor_Lists.Vector;
      Value : out Lists.Vector; Partial : out Boolean; System_Trust : Boolean := False; Fetch : Fetcher := null);
   --  The certificate authorities this computer trusts, in DER, read once per run.
   --  @return The certificates; empty where the host would not say.
   function System_Anchors return Anchor_Lists.Vector;
end Viewer_Signatures;
