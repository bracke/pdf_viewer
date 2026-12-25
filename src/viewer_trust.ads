with Ada.Strings.Unbounded;
with Pdflib;
with Viewer_Files;
with Viewer_Signatures;
with Viewer_State;

--  Certificates the user trusts for signature checks. Each is kept as DER in
--  the private state folder, named by its SHA-256, so the chosen file may move
--  or change afterwards. Certificates are public data: nothing secret is kept.
package Viewer_Trust is
   --  The most trusted certificates.
   Most_Certificates : constant := 64;
   --  The largest certificate file read, in bytes.
   Largest_File : constant := 65_536;
   --  The certificates in a PEM (one or more CERTIFICATE blocks) or DER file.
   --  @param Data The file's bytes as characters.
   --  @param Found The certificates in DER, each accepted by pdflib as a trust anchor.
   --  @return Whether there was at least one and every one decoded.
   function Decode (Data : String; Found : out Viewer_Signatures.Anchor_Lists.Vector) return Boolean;
   --  The trusted certificates kept in the private state folder.
   --  @param Store Private directory.
   --  @return The certificates in DER; unreadable or invalid files are left out.
   function Load (Store : Viewer_Files.Owner) return Viewer_Signatures.Anchor_Lists.Vector;
   --  Trust the certificates of a file.
   --  @param Store Writer lock.
   --  @param Path The user's certificate file.
   --  @param Anchors All trusted certificates afterwards.
   --  @return Ready, Read_Only without the lock, Refused (not a certificate file, or too many) or Failed.
   function Add
     (Store : Viewer_Files.Owner; Path : String; Anchors : out Viewer_Signatures.Anchor_Lists.Vector)
      return Viewer_State.Outcome;
   --  What the trusted-certificate list shows of one certificate.
   --  @field Subject The subject's common name, safe UTF-8, or empty.
   --  @field Issuer The issuer's common name, safe UTF-8, or empty.
   --  @field Expires The last day it is valid, YYYY-MM-DD, or blank.
   --  @field Fingerprint The first 16 hexadecimal digits of its SHA-256.
   type Summary is record
      Subject, Issuer : Ada.Strings.Unbounded.Unbounded_String;
      Expires : String (1 .. 10) := [others => ' '];
      Fingerprint : String (1 .. 16) := [others => ' '];
   end record;
   --  Describe a certificate.
   --  @param DER The certificate.
   --  @return Its summary; names and expiry stay empty when it does not decode.
   function Describe (DER : Pdflib.Byte_Array) return Summary;
   --  Stop trusting one certificate.
   --  @param Store Writer lock.
   --  @param DER The certificate.
   --  @param Anchors All trusted certificates afterwards.
   --  @return Ready, Read_Only without the lock or Failed.
   function Remove
     (Store : Viewer_Files.Owner; DER : Pdflib.Byte_Array; Anchors : out Viewer_Signatures.Anchor_Lists.Vector)
      return Viewer_State.Outcome;
   --  Stop trusting every certificate.
   --  @param Store Writer lock.
   --  @return Ready, Read_Only without the lock or Failed.
   function Forget (Store : Viewer_Files.Owner) return Viewer_State.Outcome;
end Viewer_Trust;
