with Pdflib.Testing.Signing;
package body Fake_Revocation is
   use type Pdflib.Signatures.Revocation_Source_Kind;

   function Fetch (Source : Pdflib.Signatures.Revocation_Source) return Pdflib.Byte_Array is
      Nothing : constant Pdflib.Byte_Array (1 .. 0) := [others => 0];
   begin
      Calls := Calls + 1;
      if Source.Kind = Pdflib.Signatures.OCSP_Source then
         OCSP_Calls := OCSP_Calls + 1;
         return Nothing;
      end if;
      return Pdflib.Testing.Signing.Revocation_List;
   end Fetch;
end Fake_Revocation;
