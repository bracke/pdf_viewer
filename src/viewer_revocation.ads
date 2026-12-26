with Pdflib;
with Pdflib.Signatures;
--  Fetching revocation data for a signature check, at the user's request: a
--  certificate revocation list with HTTP GET, or an OCSP response by posting
--  the request pdflib built. Only the URLs pdflib lists are fetched, without
--  redirects, cookies or credentials, within the limits below. Asking tells the
--  certificate's issuer which certificate is being checked, which is why it
--  only happens when the user asks.
package Viewer_Revocation is
   --  Most bytes one CRL or OCSP response may have.
   Most_Bytes : constant := 4 * 1024 * 1024;
   --  Milliseconds to connect, and to wait for each read or write.
   Connect_Milliseconds : constant := 5_000;
   Transfer_Milliseconds : constant := 10_000;
   --  The data at a revocation source.
   --  @param Source A CRL location or an OCSP responder with its request.
   --  @return The CRL or OCSP response in DER, empty when it could not be had.
   function Fetch (Source : Pdflib.Signatures.Revocation_Source) return Pdflib.Byte_Array;
end Viewer_Revocation;
