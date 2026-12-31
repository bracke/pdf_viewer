with Ada.Containers;
with Ada.Directories;
with Viewer_Document_Files;
with Ada.Numerics.Long_Elementary_Functions;
with Ada.Streams;
with Hostkit.Fs;
with Pdflib.Attachments;
with Pdflib.Contexts;
with Pdflib.Diagnostics;
with Pdflib.Display_Lists;
with Pdflib.Pages;
with Pdflib.Rendering;
with Pdflib.Text;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Viewer_Copies;
with Viewer_Page_Copies;
with Viewer_Sources;

package body Viewer_Page_Files is

   package Local renames Viewer_State;
   use type Pdflib.Status;
   use type Pdflib.Byte_Count;
   use type Local.Outcome;
   use type Ada.Streams.Stream_Element_Offset;

   --  Bytes handed to the file writer at a time.
   Part : constant := 65_536;

   function Resolution (Width, Height : Long_Float; Wanted : Long_Float := Export_DPI) return Long_Float is
      Area : constant Long_Float := Width * Height;
      Full : constant Long_Float := Area * (Wanted / 72.0) ** 2;
   begin
      if not (Width > 0.0 and then Height > 0.0) or else Area > Long_Float'Last / 4.0 then
         return 0.0;
      elsif Full <= Long_Float (Most_Pixels) then
         return Wanted;
      end if;
      return 72.0 * Long_Float'Floor
        (100.0 * Ada.Numerics.Long_Elementary_Functions.Sqrt (Long_Float (Most_Pixels) / Area)) / 100.0;
   end Resolution;

   procedure Render
     (Doc : Pdflib.Documents.Document; Page : Positive; Picture : out Imagelib.Image; Ok : out Boolean;
      Wanted : Long_Float := Export_DPI;
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices)
   is
      Descriptor : Pdflib.Pages.Page_Descriptor;
      List : Pdflib.Display_Lists.Display_List;
      Surface : Pdflib.Rendering.Surface;
      Log : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status := Pdflib.Invalid_Argument;
      DPI : Long_Float := 0.0;
   begin
      Picture := (others => <>);
      Ok := False;
      if Page <= Pdflib.Pages.Count (Doc) then
         Pdflib.Pages.Get (Doc, Page, Descriptor, Log, Result);
      end if;
      if Result = Pdflib.Success then
         DPI := Resolution (Descriptor.Width, Descriptor.Height, Wanted);
         if DPI = 0.0 then
            return;
         end if;
         List.Build (Doc, Page, Log, Result, Image_Resolution => DPI / 72.0, Layers => Layers);
         if Result = Pdflib.Unsupported_Feature then
            --  As on screen: what pdflib can draw, the rest left out.
            List.Build (Doc, Page, Log, Result, Mode => Pdflib.Display_Lists.Best_Effort,
                        Image_Resolution => DPI / 72.0, Layers => Layers);
         end if;
      end if;
      if Result in Pdflib.Success | Pdflib.Incomplete_Rendering and then List.Is_Built then
         Pdflib.Rendering.Render (List, DPI, Surface, Log, Result);
      else
         return;
      end if;
      if Result not in Pdflib.Success | Pdflib.Incomplete_Rendering or else Surface.Is_Empty
        or else Surface.Width * Surface.Height > Most_Pixels
      then
         return;
      end if;
      Picture.Width := Surface.Width;
      Picture.Height := Surface.Height;
      Picture.Pixels.Reserve_Capacity (Ada.Containers.Count_Type (Surface.Width * Surface.Height * 4));
      for Y in 0 .. Surface.Height - 1 loop
         for X in 0 .. Surface.Width - 1 loop
            declare
               P : constant Pdflib.Rendering.Pixel_Value := Surface.Pixel (X, Y);
            begin
               --  Opaque white background: premultiplied and straight values agree.
               Picture.Pixels.Append (Ada.Streams.Stream_Element (P.R));
               Picture.Pixels.Append (Ada.Streams.Stream_Element (P.G));
               Picture.Pixels.Append (Ada.Streams.Stream_Element (P.B));
               Picture.Pixels.Append (255);
            end;
         end loop;
      end loop;
      Ok := True;
   end Render;

   --  Run Fill into Path when Source opens as the state's file and Path passes the export checks.
   generic
      Extension : String;
      with procedure Fill
        (Doc : Pdflib.Documents.Document; Input : in out Viewer_Sources.File;
         Put : not null access procedure (Data : String); Ok : out Boolean);
   function Write_Checked
     (Store : Viewer_Files.Owner; Value : Local.Snapshot; Source, Path : String; Replace : Boolean)
      return Local.Outcome;

   function Write_Checked
     (Store : Viewer_Files.Owner; Value : Local.Snapshot; Source, Path : String; Replace : Boolean)
      return Local.Outcome
   is
      Check : Local.Outcome;
   begin
      Check := Local.Target (Store, Source, Path, Extension, Replace);
      if Check /= Local.Ready then
         return Check;
      end if;
      declare
         Input : aliased Viewer_Sources.File;
         Library : Pdflib.Contexts.Context;
         Doc : Pdflib.Documents.Document;
         Present : constant Boolean := not Hostkit.Fs.Entry_Is_Absent (Path);
         Usable : Boolean := True;
         procedure Produce (Put : not null access procedure (Data : String); Ok : out Boolean) is
         begin
            Fill (Doc, Input, Put, Ok);
            Usable := Ok;
         end Produce;
      begin
         Viewer_Copies.Open (Source, Value.Digest, Input, Library, Doc, Check, Repair => Value.Repair, Unlock => True);
         if Check /= Local.Ready then
            return Check;
         elsif Viewer_Files.Write_Parts (Path, Present and then Replace, Produce'Access) then
            return Local.Ready;
         end if;
         return (if Usable then Local.Failed else Local.Refused);
      end;
   end Write_Checked;

   procedure Put_Bytes (Data : Imagelib.Byte_Array; Put : not null access procedure (Data : String)) is
      First : Ada.Streams.Stream_Element_Offset := Data'First;
   begin
      while First <= Data'Last loop
         declare
            Last : constant Ada.Streams.Stream_Element_Offset :=
              Ada.Streams.Stream_Element_Offset'Min (Data'Last, First + Part - 1);
            Text : String (1 .. Natural (Last - First + 1));
         begin
            for I in Text'Range loop
               Text (I) := Character'Val (Data (First + Ada.Streams.Stream_Element_Offset (I - 1)));
            end loop;
            Put (Text);
            First := Last + 1;
         end;
      end loop;
   end Put_Bytes;

   --  The resolution Render uses for a page when DPI is asked for, as a whole number for the file.
   function Used_DPI (Doc : Pdflib.Documents.Document; Page : Positive; DPI : Viewer_Image_Files.Resolution)
     return Viewer_Image_Files.Resolution
   is
      Descriptor : Pdflib.Pages.Page_Descriptor;
      Log : Pdflib.Diagnostics.Diagnostic_List;
      Result : Pdflib.Status := Pdflib.Invalid_Argument;
   begin
      if Page <= Pdflib.Pages.Count (Doc) then
         Pdflib.Pages.Get (Doc, Page, Descriptor, Log, Result);
      end if;
      if Result /= Pdflib.Success then
         return DPI;
      end if;
      return Viewer_Image_Files.Resolution'Max
        (Viewer_Image_Files.Resolution'First, Natural (Long_Float'Floor
           (Resolution (Descriptor.Width, Descriptor.Height, Long_Float (DPI)))));
   end Used_DPI;

   --  Page as an image in Format, through Put.
   procedure Put_Page
     (Doc : Pdflib.Documents.Document; Page : Positive; Format : Viewer_Image_Files.Image_Format;
      DPI : Viewer_Image_Files.Resolution; Put : not null access procedure (Data : String); Ok : out Boolean;
      Layers : Pdflib.Optional_Content.Layer_Choices)
   is
      Picture : Imagelib.Image;
   begin
      Render (Doc, Page, Picture, Ok, Long_Float (DPI), Layers);
      if Ok then
         declare
            Data : constant Imagelib.Byte_Array :=
              Viewer_Image_Files.Encoded (Picture, Format, Used_DPI (Doc, Page, DPI), Ok);
         begin
            if Ok then
               Put_Bytes (Data, Put);
            end if;
         end;
      end if;
   end Put_Page;

   function Save_Page
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String; Page : Positive;
      Replace, Permitted : Boolean; DPI : Viewer_Image_Files.Resolution := Default_DPI;
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices)
      return Viewer_State.Outcome
   is
      procedure Fill
        (Doc : Pdflib.Documents.Document; Input : in out Viewer_Sources.File;
         Put : not null access procedure (Data : String); Ok : out Boolean)
      is
         pragma Unreferenced (Input);
      begin
         Put_Page (Doc, Page, Viewer_Image_Files.Format_Of (Path), DPI, Put, Ok, Layers);
      end Fill;
      function Write is new Write_Checked (Viewer_Image_Files.Ending (Path), Fill);
   begin
      if not Permitted or else not Viewer_Image_Files.Is_Image_Path (Path) then
         return Local.Refused;
      end if;
      return Write (Store, Value, Source, Path, Replace);
   end Save_Page;

   function Save_Pages
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String;
      Replace, Permitted : Boolean; DPI : Viewer_Image_Files.Resolution := Default_DPI;
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices)
      return Viewer_State.Outcome
   is
      Ending : constant String := Viewer_Image_Files.Ending (Path);
      --  The path chosen names no file of its own, so only its form counts here.
      Check : Local.Outcome := Local.Target (Store, Source, Path, Ending, Replace => True);
      Input : aliased Viewer_Sources.File;
      Library : Pdflib.Contexts.Context;
      Doc : Pdflib.Documents.Document;
      Count : Natural;
   begin
      if not Permitted or else not Viewer_Image_Files.Is_Image_Path (Path) then
         return Local.Refused;
      elsif Check /= Local.Ready then
         return Check;
      end if;
      Viewer_Copies.Open (Source, Value.Digest, Input, Library, Doc, Check, Repair => Value.Repair, Unlock => True);
      if Check /= Local.Ready then
         return Check;
      end if;
      Count := Pdflib.Pages.Count (Doc);
      if Count = 0 or else Count > Most_Page_Files then
         return Local.Refused;
      end if;
      --  Every path first, so that a taken name stops the export before anything is written.
      for Page in 1 .. Count loop
         Check := Local.Target (Store, Source, Viewer_Page_Copies.Part_Path (Path, Page), Ending, Replace);
         if Check /= Local.Ready then
            return Check;
         end if;
      end loop;
      for Page in 1 .. Count loop
         declare
            Target : constant String := Viewer_Page_Copies.Part_Path (Path, Page);
            Present : constant Boolean := not Hostkit.Fs.Entry_Is_Absent (Target);
            Rendered : Boolean := True;
            procedure Produce (Put : not null access procedure (Data : String); Ok : out Boolean) is
            begin
               Put_Page (Doc, Page, Viewer_Image_Files.Format_Of (Path), DPI, Put, Ok, Layers);
               Rendered := Ok;
            end Produce;
         begin
            if not Viewer_Files.Write_Parts (Target, Present and then Replace, Produce'Access) then
               return (if Rendered then Local.Failed else Local.Refused);
            end if;
         end;
      end loop;
      return (if Input.Current then Local.Ready else Local.Refused);
   end Save_Pages;

   --  The pictures a page shows, cut from the page rendered at Export_DPI: each drawn image at least
   --  Smallest_Picture points across both ways, at most Most_Pictures of them. Without any, nothing is rendered.
   function Pictures_Of (List : Pdflib.Display_Lists.Display_List) return Viewer_Document_Files.Picture_Vectors.Vector
   is separate;

   function Save_Text
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String;
      Replace, Permitted : Boolean;
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices)
      return Viewer_State.Outcome
   is
      Format : constant Viewer_Document_Files.Text_Format :=
        (if Viewer_Document_Files.Is_Text_Path (Path) then Viewer_Document_Files.Format_Of (Path)
         else Viewer_Document_Files.Plain);
      use type Viewer_Document_Files.Text_Format;
      procedure Fill
        (Doc : Pdflib.Documents.Document; Input : in out Viewer_Sources.File;
         Put : not null access procedure (Data : String); Ok : out Boolean)
      is
         Log : Pdflib.Diagnostics.Diagnostic_List;
         Code : Pdflib.Status;
         Written_Document : Viewer_Document_Files.Document;
      begin
         for Page in 1 .. Pdflib.Pages.Count (Doc) loop
            declare
               List : Pdflib.Display_Lists.Display_List;
               Data : Pdflib.Text.Extracted_Text;
               Read : Boolean := False;
            begin
               if Page > 1 and then Format = Viewer_Document_Files.Plain then
                  Put ([1 => Character'Val (12)]);
               end if;
               List.Build (Doc, Page, Log, Code, Mode => Pdflib.Display_Lists.Best_Effort, Annotations => False,
                           Layers => Layers);
               if Code in Pdflib.Success | Pdflib.Incomplete_Rendering then
                  Pdflib.Text.Extract (List, Data, Log, Code, (Include_Invisible => False, others => <>));
                  Read := Code in Pdflib.Success | Pdflib.Incomplete_Rendering | Pdflib.Incomplete_Text;
               end if;
               if Format = Viewer_Document_Files.Plain then
                  if Read then
                     Put (Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Pdflib.Text.Text (Data)));
                  end if;
               elsif Read then
                  Viewer_Document_Files.Add_Page
                    (List, Data,
                     (if Format in Viewer_Document_Files.Sheet_Format then Viewer_Document_Files.Picture_Vectors.Empty
                      else Pictures_Of (List)), Written_Document);
               else
                  --  An empty page still begins a page of its own.
                  Viewer_Document_Files.Add_Empty_Page (Written_Document);
               end if;
            end;
         end loop;
         Ok := Input.Current;
         if Ok and then Format /= Viewer_Document_Files.Plain then
            Put (Viewer_Document_Files.Written
                   (Written_Document, Format, Ada.Directories.Base_Name (Ada.Directories.Simple_Name (Source)), Ok));
         end if;
      end Fill;
      function Write is new Write_Checked (Viewer_Image_Files.Ending (Path), Fill);
   begin
      if not Permitted or else not Viewer_Document_Files.Is_Text_Path (Path) then
         return Local.Refused;
      end if;
      return Write (Store, Value, Source, Path, Replace);
   end Save_Text;

   function Save_As
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String;
      Replace : Boolean) return Viewer_State.Outcome
   is
      procedure Fill
        (Doc : Pdflib.Documents.Document; Input : in out Viewer_Sources.File;
         Put : not null access procedure (Data : String); Ok : out Boolean)
      is
         pragma Unreferenced (Doc);
         Length : constant Pdflib.Byte_Count := Input.Length;
         Offset : Pdflib.Byte_Count := 0;
      begin
         Ok := True;
         while Ok and then Offset < Length loop
            declare
               Count : constant Pdflib.Byte_Count := Pdflib.Byte_Count'Min (Part, Length - Offset);
               Buffer : Pdflib.Byte_Array (1 .. Positive (Count));
               Text : String (1 .. Natural (Count));
            begin
               Input.Read_At (Offset, Buffer, Ok);
               for I in Text'Range loop
                  Text (I) := Character'Val (Buffer (I));
               end loop;
               if Ok then
                  Put (Text);
               end if;
               Offset := Offset + Count;
            end;
         end loop;
         Ok := Ok and then Input.Current;
      end Fill;
      function Write is new Write_Checked ("pdf", Fill);
   begin
      return Write (Store, Value, Source, Path, Replace);
   end Save_As;

   function Save_Attachment
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String; Index : Positive;
      Extension : String; Replace, Permitted : Boolean) return Viewer_State.Outcome
   is
      procedure Fill
        (Doc : Pdflib.Documents.Document; Input : in out Viewer_Sources.File;
         Put : not null access procedure (Data : String); Ok : out Boolean)
      is
         Log : Pdflib.Diagnostics.Diagnostic_List;
         Code : Pdflib.Status;
         procedure Emit (Data : Pdflib.Byte_Array) is
         begin
            Put ([for I in Data'Range => Character'Val (Data (I))]);
         end Emit;
      begin
         Pdflib.Attachments.Read_Attachment (Doc, Index, Emit'Access, Log, Code);
         Ok := Code = Pdflib.Success and then Input.Current;
      end Fill;
      function Write is new Write_Checked (Extension, Fill);
   begin
      if not Permitted then
         return Local.Refused;
      end if;
      return Write (Store, Value, Source, Path, Replace);
   end Save_Attachment;

end Viewer_Page_Files;
