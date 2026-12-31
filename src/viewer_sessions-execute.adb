separate (Viewer_Sessions)
procedure Execute (S : State_Access; J : Job) is
   Obj : Source renames J.Owner.all;
   Doc : Documents.Document renames Obj.Doc;
   Result : Status renames J.Info.Result;
   Cancel : constant Cancellation.Token_Access := J.Token'Unchecked_Access;

   procedure Capture (Log : Diagnostics.Diagnostic_List) is
      use type Diagnostics.Code;
      Info : Snapshot renames J.Info;
   begin
      for I in 1 .. Diagnostics.Length (Log) loop
         declare
            Code : constant Diagnostics.Code := Diagnostics.Element (Log, I).Id;
         begin
            Info.Diagnostic := Code;
            if Code in Diagnostics.Encryption_Malformed | Diagnostics.Decryption_Failed then
               Info.Bad_Encryption := True;
            elsif Code = Diagnostics.Permissions_Inconsistent then
               Info.Inconsistent := True;
            elsif Code in Info.Repairs'Range then
               Info.Repairs (Code) := True;
               Info.Repaired := True;
            end if;
         end;
      end loop;
   end Capture;

   procedure Load is
      Hash : Documents.Source_Digest;
      Hex : constant String := "0123456789abcdef";
      Path : constant String := To_String (Obj.Path);
   begin
      if Hostkit.Fs.Is_Link (Path) then
         Result := IO_Error;
         return;
      end if;
      Obj.Path := To_Unbounded_String (Hostkit.Fs.Canonical_Path (Path));
      if Length (Obj.Path) = 0 then
         Result := IO_Error;
         return;
      end if;
      Obj.File.Acquire (To_String (Obj.Path), Result);
      if Result /= Success then
         return;
      end if;
      Doc.Open_Source (Obj.File'Unchecked_Access, S.Library, Result, Cancel,
                       J.Input.Bytes (1 .. J.Input.Used), J.Info.Repair_Mode);
      Clear (J.Input);
      Capture (Doc.Open_Diagnostics);
      if Result = Success then
         Doc.Set_Standard_Font_Directory (To_String (S.Fonts), Result);
      end if;
      if Result = Success then
         Doc.Fingerprint (Hash, Result, Cancel);
      end if;
      if Result = Success then
         for I in Hash'Range loop
            J.Info.Digest (2 * I - 1) := Hex (1 + Natural (Hash (I)) / 16);
            J.Info.Digest (2 * I) := Hex (1 + Natural (Hash (I)) mod 16);
         end loop;
         J.Info.Security := Security.Info (Doc);
         J.Info.Repaired := Doc.Was_Repaired or else J.Info.Repaired;
         J.Info.Pages := Pages.Count (Doc);
         J.Info.Size := Obj.File.Length;
         if J.Info.Pages = 0 then
            Result := Invalid_Document;
         end if;
      end if;
   end Load;

   procedure Draw is
      List : Display_Lists.Display_List;
      Log : Diagnostics.Diagnostic_List;
      Page : Pages.Page_Descriptor;
   begin
      Pages.Get (Doc, J.Page, Page, Log, Result);
      Capture (Log);
      if Result = Success then
         List.Build (Doc, J.Page, Log, Result, Cancel => Cancel,
                     Image_Resolution => Rendering.Thumbnail_Resolution (Page, J.Edge, J.Edge), Layers => J.Layers);
         Capture (Log);
         if Result = Success and then not List.Is_Complete then
            Result := Incomplete_Rendering;
         end if;
      end if;
      if Result = Success then
         S.Channel.Drawing (True);
         begin
            Rendering.Thumbnail (List, J.Edge, J.Edge, J.Image, Log, Result, Cancel => Cancel);
         exception
            when others =>  --  AQ: audited exception boundary. Restore the drawing count before propagating.
               S.Channel.Drawing (False);
               raise;
         end;
         S.Channel.Drawing (False);
         Capture (Log);
      end if;
   end Draw;
   procedure Paint is
      use type Diagnostics.Quality_Flags, Display_Lists.Build_Mode;
      P : Pixels renames J.Tile.all;
      R : Tile_Request renames P.Request;
      Log : Diagnostics.Diagnostic_List;
      Region : Rendering.Pixel_Rectangle;
   begin
      if J.Cached then
         Result := P.Outcome;
         return;
      end if;
      declare
         C : Content renames J.Content_Item.all;
         procedure Check_Annotations is
         begin
            declare
               Items : Annotations.Annotation_List;
               Read_Status : Status;
            begin
               Annotations.Get_Annotations (Doc, R.Page, Items, Log, Read_Status, Cancel);
               Capture (Log);
               C.Fixed := Read_Status /= Success;
               for I in 1 .. Items.Length loop
                  declare
                     F : constant Annotations.Annotation_Flags := Items.Element (I).Flags;
                  begin
                     C.Fixed := C.Fixed or else F.No_Zoom or else F.No_Rotate;
                  end;
               end loop;
            end;
         end Check_Annotations;

      begin
         if not J.Reuse then
            Pages.Get (Doc, R.Page, C.Descriptor, Log, Result);
            Capture (Log);
            if Result /= Success then
               return;
            end if;
         end if;
         P.Descriptor := C.Descriptor;
         Viewer_Layout.Place (P.Descriptor, R.Factor, R.Scale, R.Turn, P.Mapping, Result);
         if Result /= Success then
            return;
         end if;
         Region := Viewer_Layout.Tile (P.Mapping, R.Column, R.Row);
         if Region.Width = 0 or else Region.Height = 0 then
            Result := Invalid_Argument;
            return;
         end if;
         if not J.Reuse then
            C.List.Build (Doc, R.Page, Log, Result, Mode => R.Mode, Cancel => Cancel,
                          Image_Resolution => C.Key.Resolution, Layers => J.Layers);
            Capture (Log);
            C.Flags := Log.Flags;
            if Result /= Success and then (Result /= Incomplete_Rendering or else R.Mode = Display_Lists.Strict) then
               return;
            end if;
            Check_Annotations;
         end if;
         P.Fixed := C.Fixed;
         S.Channel.Drawing (True);
         begin
            Rendering.Render_Tile (C.List, P.Mapping.Device, Region, P.Image, Log, Result,
                                   (Samples => R.Samples, others => <>), Cancel);
         exception
            when others =>  --  AQ: audited exception boundary. Restore the drawing count before propagating.
               S.Channel.Drawing (False);
               raise;
         end;
         S.Channel.Drawing (False);
         Capture (Log);
         P.Flags := C.Flags or Log.Flags;
         if Result = Success and then not C.List.Is_Complete then
            Result := Incomplete_Rendering;
         end if;
         P.Outcome := Result;
      end;
   end Paint;
begin
   if Cancellation.Is_Requested (J.Token) then
      Result := Cancelled;
      return;
   elsif J.Opening then
      Load;
   elsif Doc.Source_Current then
      if J.Reading then
         Viewer_Text.Run (Doc, J.Request, J.Disclose, Cancel, J.Reply, Capture'Access, J.Layers);
         Result := J.Reply.Code;
      elsif J.Verifying then
         Viewer_Signatures.Read (Doc, Cancel, J.Anchors, J.Signed, J.Signed_Partial, J.System_Trust,
                                 (if J.Online then Viewer_Revocation.Fetch'Access else null));
         Viewer_Attachments.Read (Doc, Cancel, J.Attached, J.Attached_Partial);
         Viewer_Media.Read (Doc, Cancel, J.Media, J.Media_Partial);
         Viewer_Layers.Read (Doc, Cancel, J.Found_Layers, J.Layers_Partial);
         Result := Success;
      elsif J.Describing then
         declare
            Log : Diagnostics.Diagnostic_List;
         begin
            Pages.Get (Doc, J.Page, J.Descriptor, Log, Result);
            Capture (Log);
            if J.Full and then Result = Success then
               Viewer_Details.Read (Doc, J.Page, Cancel, J.Panel);
            end if;
         end;
      elsif J.Tile = null then
         Draw;
      else
         Paint;
      end if;
   end if;
   if Doc.Is_Open and then not Doc.Source_Current then
      J.Invalid := True;
      Result := IO_Error;
   elsif Cancellation.Is_Requested (J.Token) then
      Result := Cancelled;
   end if;
end Execute;
