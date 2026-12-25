with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Pdflib.Cancellation;
with Pdflib.Documents;
with Pdflib.Metadata;
with Pdflib.Signatures;

--  Inert summaries of a document's digital signatures, checked offline by pdflib.
package Viewer_Signatures is
   --  What a signature check comes to, for display.
   --  @enum Valid Unchanged since signing and the signer leads to a trusted certificate.
   --  @enum Unverified_Signer Unchanged since signing, but the signer is not checked against trusted certificates.
   --  @enum Invalid Altered, not permitted changes, revoked or an untrusted path.
   --  @enum Not_Checked The format or an algorithm is not verified.
   type Verdict is (Valid, Unverified_Signer, Invalid, Not_Checked);
   --  One checked signature.
   --  @field Kind Approval, certification or document time stamp.
   --  @field Result The verdict.
   --  @field Changed_Later Later revisions follow the signed one and are permitted.
   --  @field Weak SHA-1 or a legacy format is used.
   --  @field Field The signature field's name, safe UTF-8.
   --  @field Signer The signer's common name, safe UTF-8.
   --  @field Reason The signer's stated reason, safe UTF-8.
   --  @field Time When it was signed, as YYYY-MM-DD HH:MM, or empty.
   type Summary is record
      Kind : Pdflib.Signatures.Signature_Kind := Pdflib.Signatures.Approval;
      Result : Verdict := Not_Checked;
      Changed_Later, Weak : Boolean := False;
      Field, Signer, Reason, Time : Ada.Strings.Unbounded.Unbounded_String;
   end record;
   --  Checked signatures in field order.
   package Lists is new Ada.Containers.Vectors (Positive, Summary);
   --  The most signatures read from one document.
   Most_Signatures : constant := 64;
   --  The verdict for one pdflib result.
   --  @param Info One validated signature.
   --  @return The verdict.
   function Judge (Info : Pdflib.Signatures.Signature_Info) return Verdict;
   --  A date as YYYY-MM-DD HH:MM in its own time zone, or empty when absent or invalid.
   --  @param Date A PDF date.
   --  @return The text.
   function Image (Date : Pdflib.Metadata.Date_Value) return String;
   --  Check every signature without trust anchors, network access or document actions.
   --  @param Doc An open document.
   --  @param Cancel Worker cancellation token.
   --  @param Value The summaries.
   --  @param Partial A check failed or the list was capped.
   procedure Read
     (Doc : Pdflib.Documents.Document; Cancel : Pdflib.Cancellation.Token_Access; Value : out Lists.Vector;
      Partial : out Boolean);
end Viewer_Signatures;
