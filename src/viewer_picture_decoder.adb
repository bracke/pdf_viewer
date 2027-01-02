with Ada.Streams;
with Ada.Strings.Unbounded;
with Imagelib;
with Interfaces;
with Pdflib.Page_Copies;
with Viewer_Files;
package body Viewer_Picture_Decoder is
   use Ada.Strings.Unbounded;

   --  The preview's state. A decode carries the generation it began in; Forget moves to the next, so a decode that
   --  ends after it is dropped.
   protected Status is
      procedure Claim (Taken : out Boolean; Generation : out Natural);
      procedure Finish (Generation : Natural; Outcome : State; Pixels : Guikit.Shared_Bytes.Bytes;
                        Width, Height : Natural);
      function Current return State;
      procedure Get (Pixels : out Guikit.Shared_Bytes.Bytes; Width, Height : out Natural);
      procedure Clear;
   private
      Now : State := Idle;
      Serial : Natural := 0;
      Kept : Guikit.Shared_Bytes.Bytes;
      Kept_Width, Kept_Height : Natural := 0;
   end Status;

   protected body Status is
      procedure Claim (Taken : out Boolean; Generation : out Natural) is
      begin
         Taken := Now /= Busy;
         Generation := Serial;
         if Taken then
            Now := Busy;
            Kept := Guikit.Shared_Bytes.Empty;
            Kept_Width := 0;
            Kept_Height := 0;
         end if;
      end Claim;

      procedure Finish (Generation : Natural; Outcome : State; Pixels : Guikit.Shared_Bytes.Bytes;
                        Width, Height : Natural) is
      begin
         if Generation = Serial then
            Now := Outcome;
            Kept := Pixels;
            Kept_Width := Width;
            Kept_Height := Height;
         elsif Now = Busy then
            Now := Idle;
         end if;
      end Finish;

      function Current return State is (Now);

      procedure Get (Pixels : out Guikit.Shared_Bytes.Bytes; Width, Height : out Natural) is
      begin
         Pixels := Kept;
         Width := Kept_Width;
         Height := Kept_Height;
      end Get;

      procedure Clear is
      begin
         Serial := (if Serial = Natural'Last then 0 else Serial + 1);
         Kept := Guikit.Shared_Bytes.Empty;
         Kept_Width := 0;
         Kept_Height := 0;
         if Now /= Busy then
            Now := Idle;
         end if;
      end Clear;
   end Status;

   --  The picture at Path, decoded to at most Most_Side pixels a side, as shared RGBA bytes.
   procedure Decode (Path : String; Generation : Natural) is
      Data : constant Unbounded_String := Viewer_Files.Read (Path, Pdflib.Page_Copies.Max_Picture_Bytes);
      Bytes : Imagelib.Byte_Array (1 .. Ada.Streams.Stream_Element_Offset (Length (Data)));
      Picture : Imagelib.Image;
      Outcome : Imagelib.Outcome;
      use type Imagelib.Outcome;
   begin
      for I in Bytes'Range loop
         Bytes (I) := Ada.Streams.Stream_Element (Character'Pos (Element (Data, Positive (I))));
      end loop;
      Imagelib.Decode (Bytes, Picture, Outcome, Max_Side => Most_Side, Orient => True);
      if Outcome /= Imagelib.Decoded or else Picture.Width = 0 or else Picture.Height = 0 then
         Status.Finish (Generation, Failed, Guikit.Shared_Bytes.Empty, 0, 0);
         return;
      end if;
      declare
         procedure Fill (Target : out Guikit.Shared_Bytes.Byte_Buffer) is
         begin
            for I in Target'Range loop
               Target (I) := Interfaces.Unsigned_8 (Picture.Pixels.Element (I - Target'First));
            end loop;
         end Fill;
         Shared : constant Guikit.Shared_Bytes.Bytes :=
           Guikit.Shared_Bytes.Create (4 * Picture.Width * Picture.Height, Fill'Access);
      begin
         Status.Finish (Generation, Ready, Shared, Picture.Width, Picture.Height);
      end;
   end Decode;

   task Worker is
      entry Read (Path : String; Generation : Natural);
   end Worker;

   task body Worker is
      Wanted : Unbounded_String;
      Serial : Natural := 0;
   begin
      loop
         select
            accept Read (Path : String; Generation : Natural) do
               Wanted := To_Unbounded_String (Path);
               Serial := Generation;
            end Read;
         or
            terminate;
         end select;
         begin
            Decode (To_String (Wanted), Serial);
         exception
            when others =>  --  AQ: audited exception boundary. A picture that cannot be read must not end the worker.
               Status.Finish (Serial, Failed, Guikit.Shared_Bytes.Empty, 0, 0);
         end;
      end loop;
   end Worker;

   procedure Start (Path : String; Started : out Boolean) is
      Generation : Natural;
   begin
      Status.Claim (Started, Generation);
      if Started then
         Worker.Read (Path, Generation);
      end if;
   end Start;

   function Poll return State is (Status.Current);

   --  The last faded copy: the picture it was made from and its opacity.
   Faded : Guikit.Shared_Bytes.Bytes;
   Faded_From : Natural := Natural'Last;
   Faded_Opacity : Percent := 100;

   procedure Take (Pixels : out Guikit.Shared_Bytes.Bytes; Width, Height : out Natural; Opacity : Percent := 100) is
      Plain : Guikit.Shared_Bytes.Bytes;
   begin
      Status.Get (Plain, Width, Height);
      if Opacity = 100 or else Guikit.Shared_Bytes.Is_Empty (Plain) then
         Pixels := Plain;
         return;
      end if;
      if Faded_From /= Guikit.Shared_Bytes.Serial (Plain) or else Faded_Opacity /= Opacity then
         declare
            procedure Fill (Target : out Guikit.Shared_Bytes.Byte_Buffer) is
            begin
               Guikit.Shared_Bytes.Copy_To (Plain, Target);
               for I in Target'Range loop
                  if (I - Target'First) mod 4 = 3 then
                     Target (I) := Interfaces.Unsigned_8 (Natural (Target (I)) * Opacity / 100);
                  end if;
               end loop;
            end Fill;
         begin
            Faded := Guikit.Shared_Bytes.Create (Guikit.Shared_Bytes.Length (Plain), Fill'Access);
            Faded_From := Guikit.Shared_Bytes.Serial (Plain);
            Faded_Opacity := Opacity;
         end;
      end if;
      Pixels := Faded;
   end Take;

   procedure Forget is
   begin
      Status.Clear;
      Faded := Guikit.Shared_Bytes.Empty;
      Faded_From := Natural'Last;
   end Forget;
end Viewer_Picture_Decoder;
