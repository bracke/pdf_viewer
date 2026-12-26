with Ada.Streams;
with Ada.Strings.Unbounded;
with Http_Client.Clients;
with Http_Client.Errors;
with Http_Client.Headers;
with Http_Client.Request_Bodies;
with Http_Client.Requests;
with Http_Client.Responses;
with Http_Client.Types;
with Http_Client.URI;
package body Viewer_Revocation is
   use type Http_Client.Errors.Result_Status;
   use type Ada.Streams.Stream_Element_Offset;
   use type Pdflib.Signatures.Revocation_Source_Kind;

   Nothing : constant Pdflib.Byte_Array (1 .. 0) := [others => 0];

   --  The GET for a CRL, or the POST of the OCSP request.
   function Build
     (Source : Pdflib.Signatures.Revocation_Source; Request : out Http_Client.Requests.Request)
      return Http_Client.Errors.Result_Status
   is
      Address : Http_Client.URI.URI_Reference;
      Headers : Http_Client.Headers.Header_List := Http_Client.Headers.Empty;
      OCSP : constant Boolean := Source.Kind = Pdflib.Signatures.OCSP_Source;
      Status : Http_Client.Errors.Result_Status :=
        Http_Client.URI.Parse (Ada.Strings.Unbounded.To_String (Source.URL), Address);
   begin
      if OCSP and then Source.Request.Is_Empty then
         return Http_Client.Errors.Invalid_Request;
      end if;
      if Status = Http_Client.Errors.Ok then
         Status := Http_Client.Headers.Set
           (Headers, "Accept", (if OCSP then "application/ocsp-response" else "application/pkix-crl, */*"));
      end if;
      if Status = Http_Client.Errors.Ok and then OCSP then
         Status := Http_Client.Headers.Set (Headers, "Content-Type", "application/ocsp-request");
      end if;
      if Status = Http_Client.Errors.Ok then
         Status := Http_Client.Requests.Create
           (Method => (if OCSP then Http_Client.Types.POST else Http_Client.Types.GET), URI => Address,
            Item => Request, Headers => Headers);
      end if;
      if Status = Http_Client.Errors.Ok and then OCSP then
         declare
            Asked : constant Pdflib.Byte_Array := Source.Request.Element;
            Bytes : Ada.Streams.Stream_Element_Array (1 .. Asked'Length);
         begin
            for I in Bytes'Range loop
               Bytes (I) := Ada.Streams.Stream_Element (Asked (Asked'First + Natural (I) - 1));
            end loop;
            Status := Http_Client.Requests.Set_Body (Request, Http_Client.Request_Bodies.From_Bytes (Bytes));
         end;
      end if;
      return Status;
   end Build;

   function Fetch (Source : Pdflib.Signatures.Revocation_Source) return Pdflib.Byte_Array is
      Request : Http_Client.Requests.Request;
      Response : Http_Client.Responses.Response;
      Options : Http_Client.Clients.Execution_Options := Http_Client.Clients.Default_Execution_Options;
      Status : Http_Client.Errors.Result_Status := Build (Source, Request);
   begin
      Options.Max_Response_Size := Most_Bytes + 65_536;
      Options.Max_Body_Size := Most_Bytes;
      Options.Timeouts := (Connect => Connect_Milliseconds, Read => Transfer_Milliseconds,
                           Write => Transfer_Milliseconds);
      if Status = Http_Client.Errors.Ok then
         Status := Http_Client.Clients.Execute (Http_Client.Clients.Create, Request, Response, Options);
      end if;
      if Status /= Http_Client.Errors.Ok or else Http_Client.Responses.Status_Code (Response) /= 200 then
         return Nothing;
      end if;
      declare
         Body_Bytes : constant Ada.Streams.Stream_Element_Array := Http_Client.Responses.Response_Body_Bytes (Response);
         Result : Pdflib.Byte_Array (1 .. Body_Bytes'Length);
      begin
         if Body_Bytes'Length > Most_Bytes then
            return Nothing;
         end if;
         for I in Result'Range loop
            Result (I) := Pdflib.Byte (Body_Bytes (Body_Bytes'First + Ada.Streams.Stream_Element_Offset (I - 1)));
         end loop;
         return Result;
      end;
   end Fetch;
end Viewer_Revocation;
