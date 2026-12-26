separate (Viewer_Desktop.Show)
procedure Receive_Signed (Version : Stamp; Value : Viewer_Signatures.Lists.Vector; Partial : Boolean) is
   function Signature_Caption (S : Viewer_Signatures.Summary) return String is
      use type Pdflib.Signatures.Signature_Kind;
      function Part (Present : Boolean; Value : String) return String is (if Present then "  " & Value else "");
   begin
      return Text (case S.Result is
                      when Viewer_Signatures.Valid => "signature_valid",
                      when Viewer_Signatures.Unverified_Signer => "signature_unverified",
                      when Viewer_Signatures.Invalid => "signature_invalid",
                      when Viewer_Signatures.Not_Checked => "signature_unchecked")
        & Part (S.Kind = Pdflib.Signatures.Document_Timestamp, Text ("signature_timestamp"))
        & Part (S.Kind = Pdflib.Signatures.Certification, Text ("signature_certified"))
        & Part (Length (S.Signer) > 0, To_String (S.Signer)) & Part (Length (S.Time) > 0, To_String (S.Time))
        & Part (Length (S.Reason) > 0, To_String (S.Reason))
        & Part (S.Changed_Later, Text ("signature_changed_later")) & Part (S.Weak, Text ("signature_weak"))
        & Part (S.Unrevoked_Unknown, Text ("signature_revocation_unknown"))
        & Part (S.Checked_Online, Text ("signature_checked_online"));
   end Signature_Caption;
begin
   for I in Tabs.all'Range loop
      if Tabs (I).Id = Version.Id and then Tabs (I).Signed_Document = Version.Document then
         declare
            T : View renames Tabs (I);
         begin
            T.Signatures.Clear;
            for S of Value loop
               T.Signatures.Append
                 (Viewer_Details.Row'(Category => Viewer_Details.Signature,
                                      Caption => To_Unbounded_String (Signature_Caption (S)),
                                      Field_Name => S.Field, others => <>));
            end loop;
            if Partial then
               T.Signatures.Append
                 (Viewer_Details.Row'(Category => Viewer_Details.Signature,
                                      Caption => To_Unbounded_String (Text ("signatures_partial")),
                                      others => <>));
            end if;
            if T.Panel.Page > 0 then
               T.Panel.Entries.Prepend_Vector (T.Signatures);
            end if;
            if I = Current and then not Value.Is_Empty then
               Message := To_Unbounded_String (Text ("signatures_found"));
            end if;
            Win.Dirty := True;
         end;
      end if;
   end loop;
end Receive_Signed;
