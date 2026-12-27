with Audiolib;
with Audiolib.Buffers;
with Audiolib.Readers;
with Pdflib.Contexts;
with Pdflib.Diagnostics;
with Pdflib.Documents;
with Videolib;
with Videolib.Audio;
with Videolib.Limits;
with Videolib.Packets;
with Videolib.Playback;
with Videolib.Readers;
with Videolib.Tracks;
with Viewer_Copies;
with Viewer_Sources;

package body Viewer_Media.Preparing is
   use type Ada.Streams.Stream_Element_Offset;
   use type Pdflib.Status;
   use type Pdflib.Media.Media_Kind;
   use type Videolib.Status_Code;
   use type Videolib.Tracks.Track_Kind;
   use type Videolib.Track_Id;
   use type Audiolib.Status_Code;
   use type Audiolib.Byte_Count;
   use type Viewer_State.Outcome;

   package Local renames Viewer_State;

   --  Whether videolib plays a video track of Data.
   function Plays_Video (Data : Bytes) return Boolean is
      Session : Videolib.Playback.Session;
      Status : Videolib.Status_Code;
   begin
      Videolib.Playback.Open_Memory (Session, Data, Status);
      Videolib.Playback.Close (Session);
      return Status = Videolib.Ok;
   end Plays_Video;

   --  Appends a buffer's samples as 16-bit little-endian, stopping at Most_Bytes.
   procedure Append_Samples (Into : in out Byte_Vectors.Vector; Samples : Audiolib.Buffers.Buffer; Full : out Boolean)
   is
      Size : constant Audiolib.Byte_Count := Audiolib.Buffers.Interleaved_Bytes (Samples, Audiolib.Buffers.Signed_16);
   begin
      Full := Natural (Into.Length) + Natural (Size) > Most_Bytes;
      if Full or else Size = 0 then
         return;
      end if;
      declare
         Part : Audiolib.Byte_Array (1 .. Ada.Streams.Stream_Element_Offset (Size));
      begin
         Audiolib.Buffers.Interleave (Samples, Audiolib.Buffers.Signed_16, Part);
         for B of Part loop
            Into.Append (B);
         end loop;
      end;
   end Append_Samples;

   --  The first sound track of a container videolib reads, decoded. Rate is 0 when there is none.
   procedure Container_Sound (Data : Bytes; Samples : out Byte_Vectors.Vector; Rate, Channels : out Natural) is
      Probe : Videolib.Readers.Reader;
      Status : Videolib.Status_Code;
      Chosen : Videolib.Tracks.Track_Info;
      Found : Boolean := False;
   begin
      Samples.Clear;
      Rate := 0;
      Channels := 0;
      Videolib.Readers.Open_Memory (Probe, Data, Videolib.Readers.Default_Options, Videolib.Limits.Default_Limits,
                                    Status);
      if Status /= Videolib.Ok then
         return;
      end if;
      for T of Videolib.Readers.Inspect (Probe).Tracks loop
         if not Found and then T.Kind = Videolib.Tracks.Audio_Track and then Videolib.Audio.Decodable (T) = Videolib.Ok
         then
            Chosen := T;
            Found := True;
         end if;
      end loop;
      if not Found then
         return;
      end if;
      declare
         Reader : Videolib.Readers.Reader;
         Decoder : Videolib.Audio.Audio_Decoder;
         Packet : Videolib.Packets.Packet;
         Buffer : Audiolib.Buffers.Buffer;
         Start : Videolib.Tick;
         Options : Videolib.Readers.Reader_Options := Videolib.Readers.Default_Options;
         Full : Boolean := False;
      begin
         Options.Tracks.Append (Chosen.Id);
         Options.Include_Audio := True;
         Videolib.Readers.Open_Memory (Reader, Data, Options, Videolib.Limits.Default_Limits, Status);
         if Status = Videolib.Ok then
            Decoder.Configure (Chosen, Status);
         end if;
         while Status = Videolib.Ok and then not Full loop
            Videolib.Readers.Next_Packet (Reader, Packet, Status);
            exit when Status /= Videolib.Ok;
            if Videolib.Packets.Info (Packet).Track = Chosen.Id then
               Decoder.Decode (Packet, Buffer, Start, Status);
               if Status = Videolib.Ok then
                  Append_Samples (Samples, Buffer, Full);
               else
                  --  A damaged packet: the next one decodes on.
                  Status := Videolib.Ok;
               end if;
            end if;
         end loop;
         if Decoder.Is_Configured and then not Samples.Is_Empty then
            Rate := Decoder.Description.Sample_Rate;
            Channels := Natural (Decoder.Description.Channels);
         end if;
      end;
   end Container_Sound;

   --  A file audiolib reads, decoded. Rate is 0 when it reads none.
   procedure File_Sound (Data : Bytes; Samples : out Byte_Vectors.Vector; Rate, Channels : out Natural) is
      Reader : Audiolib.Readers.Reader;
      Buffer : Audiolib.Buffers.Buffer;
      Status : Audiolib.Status_Code;
      Full : Boolean := False;
   begin
      Samples.Clear;
      Rate := 0;
      Channels := 0;
      Reader.Open_Memory (Data, Status);
      while Status = Audiolib.Ok and then not Full loop
         Reader.Read (Buffer, 4_096, Status);
         exit when Status /= Audiolib.Ok;
         Append_Samples (Samples, Buffer, Full);
      end loop;
      if Reader.Is_Open and then not Samples.Is_Empty then
         Rate := Reader.Description.Sample_Rate;
         Channels := Natural (Reader.Description.Channels);
      end if;
   end File_Sound;

   function Prepare
     (Source : String; Digest : Viewer_Sessions.Fingerprint; Repair : Boolean; Item : Summary;
      Result : out Prepared) return Viewer_State.Outcome
   is
      Input : aliased Viewer_Sources.File;
      Library : Pdflib.Contexts.Context;
      Doc : Pdflib.Documents.Document;
      Check : Local.Outcome;
      Data : Byte_Vectors.Vector;
      Too_Big : Boolean := False;
      Log : Pdflib.Diagnostics.Diagnostic_List;
      Code : Pdflib.Status;
      Samples : Byte_Vectors.Vector;
      Rate, Channels : Natural := 0;

      procedure Emit (Part : Pdflib.Byte_Array) is
      begin
         if Natural (Data.Length) + Part'Length > Most_Bytes then
            Too_Big := True;
         elsif not Too_Big then
            for B of Part loop
               Data.Append (Ada.Streams.Stream_Element (B));
            end loop;
         end if;
      end Emit;
   begin
      Result := (Title => Item.Name, others => <>);
      if not Item.Embedded then
         return Local.Refused;
      end if;
      Viewer_Copies.Open (Source, Digest, Input, Library, Doc, Check, Repair => Repair, Unlock => True);
      if Check /= Local.Ready then
         return Check;
      end if;
      Pdflib.Media.Read_Media (Doc, Item.Index, Emit'Access, Log, Code);
      if Code /= Pdflib.Success or else not Input.Current then
         return Local.Failed;
      elsif Too_Big or else Data.Is_Empty then
         return Local.Refused;
      end if;
      declare
         Raw : Bytes_Access := To_Bytes (Data);
      begin
         Data.Clear;
         if Item.Kind = Pdflib.Media.Sound then
            if Item.Format.Compressed or else Item.Format.Rate = 0 then
               Free (Raw);
               return Local.Refused;
            end if;
            Decode_Sound (Item.Format, Raw.all, Samples);
            Result.Wave := Wave_Of (Samples, Item.Format.Rate, Item.Format.Channels);
            Result.Rate := Item.Format.Rate;
            Result.Channels := Item.Format.Channels;
            Free (Raw);
            return Local.Ready;
         end if;
         if Plays_Video (Raw.all) then
            Container_Sound (Raw.all, Samples, Rate, Channels);
            Result.Video := Raw;
         else
            File_Sound (Raw.all, Samples, Rate, Channels);
            Free (Raw);
            if Rate = 0 then
               return Local.Refused;
            end if;
         end if;
         if Rate > 0 and then Channels > 0 then
            Result.Wave := Wave_Of (Samples, Rate, Channels);
            Result.Rate := Rate;
            Result.Channels := Channels;
         end if;
         return Local.Ready;
      end;
   end Prepare;

end Viewer_Media.Preparing;
