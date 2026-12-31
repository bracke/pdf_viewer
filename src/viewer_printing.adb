with Ada.Calendar;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Streams;
with Ada.Strings.Fixed;
with Ada.Unchecked_Deallocation;
with Hostkit.Descriptors;
with Hostkit.Fs;
with Hostkit.Spawn;
with Hostkit.Spawn.Supervision;
with Imagelib;
with Imagelib.Encoding;
with Pdflib.Contexts;
with Pdflib.Documents;
with Pdflib.Limits;
with Viewer_Copies;
with Viewer_Files;
with Viewer_Page_Copies;
with Viewer_Page_Files;
with Viewer_Print_Layout;
with Viewer_Print_Sheets;
with Viewer_Sessions;
with Viewer_Sources;

package body Viewer_Printing is
   use Ada.Strings.Unbounded;
   use type Ada.Calendar.Time;
   use type Ada.Streams.Stream_Element_Offset;
   use type Hostkit.Host.Kind;
   use type Hostkit.Printing.Paper_Orientation;
   use type Hostkit.Descriptors.Transfer_Outcome;
   use type Hostkit.Spawn.Spawn_Outcome;
   use type Hostkit.Spawn.Wait_State;
   use type Viewer_State.Outcome;
   use type Pdflib.Status;
   package Local renames Viewer_State;
   package Choices renames Pdflib.Page_Copies.Choice_Vectors;

   function Item (Text : String) return Unbounded_String renames To_Unbounded_String;

   function Lines (Output : String) return Hostkit.String_Vectors.Vector is
      Result : Hostkit.String_Vectors.Vector;
      First : Positive := Output'First;
      procedure Take (Last : Natural) is
         Line : String renames Output (First .. Last);
         Low : Positive := Line'First;
         High : Natural := Line'Last;
      begin
         while Low <= High and then Line (Low) in ' ' | ASCII.HT loop
            Low := Low + 1;
         end loop;
         while High >= Low and then Line (High) in ' ' | ASCII.HT | ASCII.CR loop
            High := High - 1;
         end loop;
         if Low <= High and then not Result.Contains (Item (Line (Low .. High))) then
            Result.Append (Item (Line (Low .. High)));
         end if;
      end Take;
   begin
      for I in Output'Range loop
         if Output (I) = ASCII.LF then
            Take (I - 1);
            First := I + 1;
         end if;
      end loop;
      if First <= Output'Last then
         Take (Output'Last);
      end if;
      return Result;
   end Lines;

   function Destinations (Output : String) return Hostkit.String_Vectors.Vector renames Lines;

   function Default_Of (Output : String) return String is
      Marker : constant String := "system default destination: ";
   begin
      for L of Lines (Output) loop
         declare
            Line : constant String := To_String (L);
         begin
            if Line'Length > Marker'Length and then Line (Line'First .. Line'First + Marker'Length - 1) = Marker then
               return Line (Line'First + Marker'Length .. Line'Last);
            end if;
         end;
      end loop;
      return "";
   end Default_Of;

   function Run
     (Program : String; Arguments : Hostkit.String_Vectors.Vector; Output : out Unbounded_String) return Boolean
   is
      Ends : Hostkit.Descriptors.Pipe_Ends;
      With_Options : Hostkit.Spawn.Options;
      Child : Hostkit.Spawn.Process_Handle;
      Status : Hostkit.Spawn.Status;
      Deadline : constant Ada.Calendar.Time := Ada.Calendar.Clock + Duration (Most_Seconds);
      Buffer : Ada.Streams.Stream_Element_Array (1 .. 4_096);
      Last : Ada.Streams.Stream_Element_Offset;
      Read : Hostkit.Descriptors.Transfer_Outcome;
      Ended : Boolean := False;
      procedure Keep (Name, Value : String) is
      begin
         if Name not in "LC_ALL" | "LANG" | "LANGUAGE" | "LC_MESSAGES" then
            With_Options.Environment.Append (Item (Name & "=" & Value));
         end if;
      end Keep;
   begin
      Output := Null_Unbounded_String;
      if not Hostkit.Descriptors.Create_Pipe (Ends) then
         return False;
      elsif not Hostkit.Descriptors.Set_Inheritable (Ends.Write_End, True) then
         Hostkit.Descriptors.Close (Ends.Read_End);
         Hostkit.Descriptors.Close (Ends.Write_End);
         return False;
      end if;
      --  The C locale, so lpstat's words are the ones Default_Of reads.
      With_Options.Replace_Environment := True;
      Ada.Environment_Variables.Iterate (Keep'Access);
      With_Options.Environment.Append (Item ("LC_ALL=C"));
      With_Options.Output := Ends.Write_End;
      With_Options.Error_Output := Ends.Write_End;
      if Hostkit.Spawn.Start (Program, Arguments, With_Options, Child) /= Hostkit.Spawn.Spawn_Ok then
         Hostkit.Descriptors.Close (Ends.Read_End);
         Hostkit.Descriptors.Close (Ends.Write_End);
         return False;
      end if;
      Hostkit.Descriptors.Close (Ends.Write_End);
      while not Ended and then Ada.Calendar.Clock < Deadline loop
         if Hostkit.Descriptors.Wait_Readable (Ends.Read_End, 500) then
            Read := Hostkit.Descriptors.Read (Ends.Read_End, Buffer, Last);
            if Read = Hostkit.Descriptors.Transfer_Ok then
               for B of Buffer (Buffer'First .. Last) loop
                  if Length (Output) < Most_Output then
                     Append (Output, Character'Val (B));
                  end if;
               end loop;
            else
               Ended := True;
            end if;
         end if;
      end loop;
      Hostkit.Descriptors.Close (Ends.Read_End);
      if not Ended then
         --  A spooler that hangs, such as one waiting for a printer server that does not answer.
         Ended := Hostkit.Spawn.Supervision.Stop_Now (Child);
      end if;
      Ended := Hostkit.Spawn.Wait (Child, Hostkit.Spawn.Wait_Block, Status);
      Hostkit.Spawn.Release (Child);
      return Ended and then Status.State = Hostkit.Spawn.Wait_Exited and then Status.Exit_Code = 0;
   end Run;

   procedure Find_Printers (Names : out Hostkit.String_Vectors.Vector; Default : out Unbounded_String) is
      Output : Unbounded_String;
      Arguments : Hostkit.String_Vectors.Vector;
   begin
      Names.Clear;
      Default := Null_Unbounded_String;
      case Hostkit.Host.Current is
         when Hostkit.Host.Windows =>
            Names := Hostkit.Printing.Printers;
            Default := Item (Hostkit.Printing.Default_Printer);
         when Hostkit.Host.Linux | Hostkit.Host.MacOS =>
            Arguments.Append (Item ("-e"));
            if Run (To_String (Lister), Arguments, Output) then
               Names := Destinations (To_String (Output));
            end if;
            Arguments.Replace_Element (1, Item ("-d"));
            if Run (To_String (Lister), Arguments, Output) then
               Default := Item (Default_Of (To_String (Output)));
            end if;
         when Hostkit.Host.Unsupported => null;
      end case;
   end Find_Printers;

   function Chosen (Job : Options; Count : Positive; Pages : out Choices.Vector) return Boolean is
   begin
      if Length (Job.Pages) = 0 then
         return Viewer_Page_Copies.Parse (Viewer_Page_Copies.All_Pages (Count), Count, Pages);
      end if;
      return Viewer_Page_Copies.Parse (To_String (Job.Pages), Count, Pages);
   end Chosen;

   function Page_Ranges (Pages : Choices.Vector) return String is
      Result : Unbounded_String;
      I : Positive := 1;
      function Image (N : Positive) return String is
         Text : constant String := N'Image;
      begin
         return Text (Text'First + 1 .. Text'Last);
      end Image;
   begin
      while I <= Pages.Last_Index loop
         declare
            Last : Positive := I;
         begin
            --  A run of following pages is written as a range.
            while Last < Pages.Last_Index and then Pages (Last + 1).Page = Pages (Last).Page + 1 loop
               Last := Last + 1;
            end loop;
            if Length (Result) > 0 then
               Append (Result, ",");
            end if;
            Append (Result, Image (Pages (I).Page));
            if Last > I then
               Append (Result, "-" & Image (Pages (Last).Page));
            end if;
            I := Last + 1;
         end;
      end loop;
      return To_String (Result);
   end Page_Ranges;

   function Sheet_Count (Job : Options) return Positive is
     (if Job.Booklet then 2
      elsif (for some C of Viewer_Print_Layout.Per_Sheet_Choices => C = Job.Per_Sheet) then Job.Per_Sheet else 1);

   function As_Sheets (Job : Options; Host : Hostkit.Host.Kind) return Boolean is
     (Host = Hostkit.Host.Windows or else Job.Booklet);

   function Media_Name (Paper : Hostkit.Printing.Paper_Size) return String is
     (case Paper is
         when Hostkit.Printing.Printer_Paper => "",
         when Hostkit.Printing.A4 => "A4",
         when Hostkit.Printing.Letter => "Letter",
         when Hostkit.Printing.Legal => "Legal",
         when Hostkit.Printing.A3 => "A3",
         when Hostkit.Printing.A5 => "A5");

   --  lp's options for the paper, orientation, pages per sheet and scaling.
   procedure Add_Layout (Job : Options; Kind : File_Kind; Result : in out Hostkit.String_Vectors.Vector) is
      Count : constant String := Sheet_Count (Job)'Image;
      Laid_Out : constant Boolean := Kind = Sheet_Pictures;
      procedure Option (Text : String) is
      begin
         Result.Append (Item ("-o"));
         Result.Append (Item (Text));
      end Option;
   begin
      if Media_Name (Job.Paper) /= "" then
         Option ("media=" & Media_Name (Job.Paper));
      end if;
      if not Laid_Out and then Job.Orientation /= Hostkit.Printing.Printer_Orientation then
         Option (if Job.Orientation = Hostkit.Printing.Landscape then "orientation-requested=4"
                 else "orientation-requested=3");
      end if;
      if not Laid_Out and then Sheet_Count (Job) > 1 then
         Option ("number-up=" & Count (Count'First + 1 .. Count'Last));
         Option ("number-up-layout=lrtb");
      end if;
      if Laid_Out or else not Job.Actual_Size then
         Option ("fit-to-page");
         return;
      end if;
      Option ("print-scaling=none");
      if Kind = Page_Pictures then
         --  The pictures' own resolution, so they print at the pages' size.
         Option ("ppi=" & Ada.Strings.Fixed.Trim (Integer (Print_DPI)'Image, Ada.Strings.Left));
      end if;
   end Add_Layout;

   function Arguments
     (Job : Options; Title, Ranges : String; Files : Hostkit.String_Vectors.Vector;
      Kind : File_Kind := Document_File) return Hostkit.String_Vectors.Vector
   is
      Result : Hostkit.String_Vectors.Vector;
      procedure Add (Text : String) is
      begin
         Result.Append (Item (Text));
      end Add;
      Copies : constant String := Positive'Min (Job.Copies, Most_Copies)'Image;
   begin
      if Length (Job.Printer) > 0 then
         Add ("-d");
         Add (To_String (Job.Printer));
      end if;
      Add ("-n");
      Add (Copies (Copies'First + 1 .. Copies'Last));
      Add ("-o");
      Add (if Job.Booklet then "sides=two-sided-short-edge"
           elsif Job.Two_Sided then "sides=two-sided-long-edge" else "sides=one-sided");
      Add_Layout (Job, Kind, Result);
      if Title'Length > 0 then
         Add ("-t");
         Add (Title);
      end if;
      if Ranges'Length > 0 then
         Add ("-o");
         Add ("page-ranges=" & Ranges);
      end if;
      for F of Files loop
         --  A file named like an option is still a file.
         Add ((if Length (F) > 0 and then Element (F, 1) = '-' then "./" else "") & To_String (F));
      end loop;
      return Result;
   end Arguments;

   function As_Pictures (Value : Local.Snapshot; Host : Hostkit.Host.Kind) return Boolean is
     (Host = Hostkit.Host.Windows or else Value.Encrypted);

   type Pixel_Access is access Ada.Streams.Stream_Element_Array;
   procedure Free is new Ada.Unchecked_Deallocation (Ada.Streams.Stream_Element_Array, Pixel_Access);

   type Byte_Access is access Imagelib.Byte_Array;
   procedure Free is new Ada.Unchecked_Deallocation (Imagelib.Byte_Array, Byte_Access);

   --  Stack of the task that encodes a PNG: the compressor copies its whole input onto the stack,
   --  four bytes a pixel, so a sheet of Viewer_Print_Sheets.Most_Pixels needs a few times that.
   Encoder_Stack : constant := 1_024 * 1_024 * 1_024;

   --  Picture as PNG, encoded in a task of its own with room for the compressor; null when it fails.
   procedure Encode (Picture : Imagelib.Image; Data : out Byte_Access) is
   begin
      Data := null;
      declare
         task Encoder with Storage_Size => Encoder_Stack;
         task body Encoder is
         begin
            Data := new Imagelib.Byte_Array'(Imagelib.Encoding.To_PNG (Picture));
         exception
            when others =>  --  AQ: audited exception boundary. A failed encoding is no picture, and the job fails.
               Data := null;
         end Encoder;
      begin
         null;
      end;
   end Encode;

   --  One picture to the Windows spooler, or as a PNG file in Folder for lp.
   function Put_Picture
     (Spool : Hostkit.Printing.Job; Picture : Imagelib.Image; Folder : String;
      Files : in out Hostkit.String_Vectors.Vector; Host : Hostkit.Host.Kind) return Boolean
   is
   begin
      if Host = Hostkit.Host.Windows then
         declare
            Size : constant Ada.Streams.Stream_Element_Offset :=
              Ada.Streams.Stream_Element_Offset (Picture.Pixels.Length);
            Pixels : Pixel_Access := new Ada.Streams.Stream_Element_Array (1 .. Size);
            Spooled : Boolean;
         begin
            for I in Pixels'Range loop
               Pixels (I) := Picture.Pixels (Natural (I - 1));
            end loop;
            Spooled := Hostkit.Printing.Put_Page (Spool, Picture.Width, Picture.Height, Pixels.all);
            Free (Pixels);
            return Spooled;
         end;
      end if;
      declare
         Data : Byte_Access;
         Path : constant String := Folder & "/page-" & Viewer_Files.Random_ID & ".png";
         --  The PNG in parts, so a large one never sits on the stack.
         procedure Fill (Put : not null access procedure (Data : String); Ok : out Boolean) is
            First : Ada.Streams.Stream_Element_Offset := Data'First;
         begin
            while First <= Data'Last loop
               declare
                  Last : constant Ada.Streams.Stream_Element_Offset :=
                    Ada.Streams.Stream_Element_Offset'Min (Data'Last, First + 65_535);
                  Text : String (1 .. Natural (Last - First + 1));
               begin
                  for I in Text'Range loop
                     Text (I) := Character'Val (Data (First + Ada.Streams.Stream_Element_Offset (I - 1)));
                  end loop;
                  Put (Text);
                  First := Last + 1;
               end;
            end loop;
            Ok := True;
         end Fill;
         Written : Boolean;
      begin
         Encode (Picture, Data);
         if Data = null then
            return False;
         end if;
         Written := Viewer_Files.Write_Parts (Path, False, Fill'Access);
         Free (Data);
         if Written then
            Files.Append (Item (Path));
         end if;
         return Written;
      end;
   end Put_Picture;

   --  How a sheet is turned for the Windows spooler.
   function Settings_Of (Job : Options; Landscape : Boolean) return Hostkit.Printing.Job_Settings is
     ((Copies => Positive'Min (Job.Copies, Most_Copies),
       Sides => (if Job.Booklet then Hostkit.Printing.Short_Edge
                 elsif Job.Two_Sided then Hostkit.Printing.Long_Edge else Hostkit.Printing.One_Sided),
       Paper => Job.Paper,
       Orientation => (if Landscape then Hostkit.Printing.Landscape else Hostkit.Printing.Portrait)));

   --  The sheets put together here: to the Windows spooler at the printer's printable area, or as PNG
   --  files of the paper's size to lp.
   function Print_Sheets
     (Doc : Pdflib.Documents.Document; Pages : Choices.Vector; Job : Options; Title, Folder : String;
      Host : Hostkit.Host.Kind) return Local.Outcome
   is
      package Layout renames Viewer_Print_Layout;
      Spool : Hostkit.Printing.Job;
      Files : Hostkit.String_Vectors.Vector;
      Output : Unbounded_String;
      Count : constant Positive := Sheet_Count (Job);
      First : constant Layout.Size := Viewer_Print_Sheets.Page_Size (Doc, Pages.First_Element.Page);
      Paper : constant Layout.Size := Layout.Paper_Points (Job.Paper);
      Landscape : constant Boolean := Layout.Lies_Landscape (Job.Orientation, Count, Job.Booklet, Paper, First);
      Sheet : Layout.Size := Layout.Turned (Paper, Landscape);
      Dots : Long_Float := Print_DPI;
      Printer : constant String :=
        (if Length (Job.Printer) > 0 then To_String (Job.Printer) else Hostkit.Printing.Default_Printer);
   begin
      if Host = Hostkit.Host.Windows then
         if not Hostkit.Printing.Start (Printer, Title, Settings_Of (Job, Landscape), Spool) then
            return Local.Failed;
         end if;
         declare
            Width, Height, Dots_X, Dots_Y : Natural;
         begin
            Hostkit.Printing.Measure (Spool, Width, Height, Dots_X, Dots_Y);
            if Width = 0 or else Height = 0 or else Dots_X = 0 or else Dots_Y = 0 then
               Hostkit.Printing.Cancel (Spool);
               return Local.Failed;
            end if;
            Sheet := (Long_Float (Width) / Long_Float (Dots_X) * 72.0,
                      Long_Float (Height) / Long_Float (Dots_Y) * 72.0);
            Dots := Long_Float'Min (Long_Float (Dots_X), Print_DPI);
         end;
      end if;
      Dots := Viewer_Print_Sheets.Dots_For (Sheet, Dots);
      for Side of Layout.Sides (Natural (Pages.Length), Count, Job.Booklet) loop
         declare
            Picture : Imagelib.Image;
            Ok : Boolean;
         begin
            Viewer_Print_Sheets.Compose
              (Doc, Pages, Side, Layout.Best_Grid (Count, Sheet, First), Sheet, Dots, Job.Actual_Size, Picture, Ok);
            if not Ok or else not Put_Picture (Spool, Picture, Folder, Files, Host) then
               Hostkit.Printing.Cancel (Spool);
               return Local.Failed;
            end if;
         end;
      end loop;
      if Host = Hostkit.Host.Windows then
         return (if Hostkit.Printing.Finish (Spool) then Local.Ready else Local.Failed);
      end if;
      return (if Run (To_String (Spooler), Arguments (Job, Title, "", Files, Sheet_Pictures), Output) then Local.Ready
              else Local.Failed);
   end Print_Sheets;

   --  The pages as pictures, or sheets of them, to the printer.
   function Print_Pictures
     (Doc : Pdflib.Documents.Document; Pages : Choices.Vector; Job : Options; Title, Folder : String;
      Host : Hostkit.Host.Kind) return Local.Outcome
   is
      Spool : Hostkit.Printing.Job;
      Files : Hostkit.String_Vectors.Vector;
      Output : Unbounded_String;
   begin
      if As_Sheets (Job, Host) then
         return Print_Sheets (Doc, Pages, Job, Title, Folder, Host);
      end if;
      for P of Pages loop
         declare
            Picture : Imagelib.Image;
            Ok : Boolean;
         begin
            Viewer_Page_Files.Render (Doc, P.Page, Picture, Ok, Print_DPI);
            if not Ok or else not Put_Picture (Spool, Picture, Folder, Files, Host) then
               return Local.Failed;
            end if;
         end;
      end loop;
      return (if Run (To_String (Spooler), Arguments (Job, Title, "", Files, Page_Pictures), Output) then Local.Ready
              else Local.Failed);
   end Print_Pictures;

   --  Writes the chosen pages of Doc as a new PDF at Path, so lp's number-up, which counts the
   --  sheets' pages rather than the document's, needs no page-ranges.
   function Write_Chosen (Doc : Pdflib.Documents.Document; Pages : Choices.Vector; Path : String) return Boolean is
      Data : Unbounded_String;
      Code : Pdflib.Status;
      procedure Emit (Part : Pdflib.Byte_Array) is
      begin
         for B of Part loop
            Append (Data, Character'Val (B));
         end loop;
      end Emit;
   begin
      Pdflib.Page_Copies.Write (Doc, Doc, Pages, Emit'Access, Code);
      return Code = Pdflib.Success and then Viewer_Files.Write (Path, To_String (Data));
   end Write_Chosen;

   function Print
     (Value : Viewer_State.Snapshot; Source : String; Job : Options;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector; Title : String;
      Host : Hostkit.Host.Kind := Hostkit.Host.Current;
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices)
      return Viewer_State.Outcome
   is
      use type Pdflib.Optional_Content.Layer_Id;
      Pages : Choices.Vector;
      Marked : constant Boolean := Job.Marks and then Viewer_Copies.Has_Marks (Value, Fills);
      --  Printed from a copy when it has marks or the layers were switched.
      With_Marks : constant Boolean := Marked or else (for some C of Layers => C.Layer /= 0);
      Held : aliased Viewer_Sessions.Secret;
      Found : Boolean;
      Folder : constant String := Hostkit.Fs.Create_Temporary_Directory ("pdf-viewer-print");
      Copy : constant String := Folder & "/marked.pdf";
      Chosen_Copy : constant String := Folder & "/chosen.pdf";
      Result : Local.Outcome;

      function Key return access constant Viewer_Sessions.Secret is (if Found then Held'Access else null);

      --  Opens what is printed, the copy with marks or the source as it is, and hands it to Action.
      function With_Printed
        (Action : not null access function (Doc : Pdflib.Documents.Document) return Local.Outcome)
         return Local.Outcome
      is
         Input : aliased Viewer_Sources.File;
         Library : Pdflib.Contexts.Context;
         Doc : Pdflib.Documents.Document;
         Code : Pdflib.Status := Pdflib.Success;
         Check : Local.Outcome := Local.Ready;
         procedure Open_With (Password : String) is
         begin
            Pdflib.Documents.Open_File (Doc, Copy, Pdflib.Limits.Default_Profile, Code, Password => Password,
                                        Repair => False);
         end Open_With;
      begin
         if With_Marks then
            if Found then
               Viewer_Sessions.Use_Text (Held, Open_With'Access);
            else
               Open_With ("");
            end if;
            if Code /= Pdflib.Success then
               return Local.Failed;
            end if;
         else
            Viewer_Copies.Open (Source, Value.Digest, Input, Library, Doc, Check, Repair => Value.Repair,
                                Unlock => True, Key => Key);
            if Check /= Local.Ready then
               return Check;
            end if;
         end if;
         return Action (Doc);
      end With_Printed;

      function Pictures (Doc : Pdflib.Documents.Document) return Local.Outcome is
        (Print_Pictures (Doc, Pages, Job, Title, Folder, Host));

      --  Several pages a sheet of a page list: the chosen pages as their own PDF, or as pictures
      --  when that cannot be written.
      function Choose (Doc : Pdflib.Documents.Document) return Local.Outcome is
        (if Write_Chosen (Doc, Pages, Chosen_Copy) then Local.Ready else Pictures (Doc));

      --  Only that the source is still the document's file.
      function Checked (Doc : Pdflib.Documents.Document) return Local.Outcome is
         pragma Unreferenced (Doc);
      begin
         return Local.Ready;
      end Checked;

      --  The PDF itself to lp, with the pages as page-ranges.
      function Print_Document return Local.Outcome is
         Files : Hostkit.String_Vectors.Vector;
         Output : Unbounded_String;
         Grouped : constant Boolean := Sheet_Count (Job) > 1 and then Length (Job.Pages) > 0;
         Ranges : constant String := (if Length (Job.Pages) = 0 or else Grouped then "" else Page_Ranges (Pages));
         Check : constant Local.Outcome := With_Printed (if Grouped then Choose'Access else Checked'Access);
      begin
         if Check /= Local.Ready then
            return Check;
         elsif Grouped and then not Ada.Directories.Exists (Chosen_Copy) then
            --  Printed as pictures already.
            return Local.Ready;
         end if;
         Files.Append (Item (if Grouped then Chosen_Copy elsif With_Marks then Copy else Source));
         return (if Run (To_String (Spooler), Arguments (Job, Title, Ranges, Files), Output) then Local.Ready
                 else Local.Failed);
      end Print_Document;
   begin
      Viewer_Copies.Save_Key.Take (Held, Found);
      if Folder = "" then
         return Local.Failed;
      elsif not Chosen (Job, Value.Pages, Pages) then
         Ada.Directories.Delete_Tree (Folder);
         return Local.Refused;
      end if;
      Result := Local.Ready;
      if With_Marks then
         Result := Viewer_Copies.Write_Copy (Value, Source, Copy, Fills, Key, Marks => Marked, Layers => Layers);
      end if;
      if Result = Local.Ready then
         Result := (if As_Pictures (Value, Host) or else As_Sheets (Job, Host) then With_Printed (Pictures'Access)
                    else Print_Document);
      end if;
      Ada.Directories.Delete_Tree (Folder);
      return Result;
   end Print;
end Viewer_Printing;
