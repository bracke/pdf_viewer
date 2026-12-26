with Pdflib;
with Pdflib.Signatures;
--  A revocation fetcher for tests that never goes online: CRL sources get the test root's
--  revocation list, OCSP responders nothing.
package Fake_Revocation is
   --  How many times Fetch was called, and how many of the calls were for an OCSP responder.
   Calls, OCSP_Calls : Natural := 0;
   --  The test root's CRL for a CRL source, empty for an OCSP responder.
   --  @param Source A revocation source.
   --  @return The data.
   function Fetch (Source : Pdflib.Signatures.Revocation_Source) return Pdflib.Byte_Array;
end Fake_Revocation;
