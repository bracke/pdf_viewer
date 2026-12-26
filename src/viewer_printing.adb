with Ada.Calendar;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Streams;
with Ada.Unchecked_Deallocation;
with Hostkit.Descriptors;
with Hostkit.Fs;
with Hostkit.Printing;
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
with Viewer_Sessions;
with Viewer_Sources;

package body Viewer_Printing is
   use Ada.Strings.Unbounded;
   use type Ada.Calendar.Time;
   use type Ada.Streams.Stream_Element_Offset;
   use type Hostkit.Host.Kind;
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

   function Arguments
     (Job : Options; Title, Ranges : String; Files : Hostkit.String_Vectors.Vector)
      return Hostkit.String_Vectors.Vector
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
      Add (if Job.Two_Sided then "sides=two-sided-long-edge" else "sides=one-sided");
      Add ("-o");
      Add ("fit-to-page");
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

   --  The pages as pictures: to the Windows spooler, or as PNG files to lp.
   function Print_Pictures
     (Doc : Pdflib.Documents.Document; Pages : Choices.Vector; Job : Options; Title, Folder : String;
      Host : Hostkit.Host.Kind) return Local.Outcome
   is
      Spool : Hostkit.Printing.Job;
      Files : Hostkit.String_Vectors.Vector;
      Output : Unbounded_String;
      Printer : constant String :=
        (if Length (Job.Printer) > 0 then To_String (Job.Printer) else Hostkit.Printing.Default_Printer);
   begin
      if Host = Hostkit.Host.Windows
        and then not Hostkit.Printing.Start (Printer, Title, Positive'Min (Job.Copies, Most_Copies), Job.Two_Sided,
                                             Spool)
      then
         return Local.Failed;
      end if;
      for P of Pages loop
         declare
            Picture : Imagelib.Image;
            Ok : Boolean;
         begin
            Viewer_Page_Files.Render (Doc, P.Page, Picture, Ok, Print_DPI);
            if not Ok then
               Hostkit.Printing.Cancel (Spool);
               return Local.Failed;
            end if;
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
                  if not Spooled then
                     Hostkit.Printing.Cancel (Spool);
                     return Local.Failed;
                  end if;
               end;
            else
               declare
                  Data : constant Imagelib.Byte_Array := Imagelib.Encoding.To_PNG (Picture);
                  Text : String (1 .. Data'Length);
                  Path : constant String := Folder & "/page-" & Viewer_Files.Random_ID & ".png";
               begin
                  for I in Text'Range loop
                     Text (I) := Character'Val (Data (Data'First + Ada.Streams.Stream_Element_Offset (I - 1)));
                  end loop;
                  if not Viewer_Files.Write (Path, Text) then
                     return Local.Failed;
                  end if;
                  Files.Append (Item (Path));
               end;
            end if;
         end;
      end loop;
      if Host = Hostkit.Host.Windows then
         return (if Hostkit.Printing.Finish (Spool) then Local.Ready else Local.Failed);
      end if;
      return (if Run (To_String (Spooler), Arguments (Job, Title, "", Files), Output) then Local.Ready
              else Local.Failed);
   end Print_Pictures;

   function Print
     (Value : Viewer_State.Snapshot; Source : String; Job : Options;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector; Title : String;
      Host : Hostkit.Host.Kind := Hostkit.Host.Current) return Viewer_State.Outcome
   is
      Pages : Choices.Vector;
      With_Marks : constant Boolean := Job.Marks and then Viewer_Copies.Has_Marks (Value, Fills);
      Held : aliased Viewer_Sessions.Secret;
      Found : Boolean;
      Folder : constant String := Hostkit.Fs.Create_Temporary_Directory ("pdf-viewer-print");
      Copy : constant String := Folder & "/marked.pdf";
      Result : Local.Outcome;

      function Key return access constant Viewer_Sessions.Secret is (if Found then Held'Access else null);

      --  Open what is printed: the copy with marks, or the source as it is.
      function Print_Open return Local.Outcome is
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
         return Print_Pictures (Doc, Pages, Job, Title, Folder, Host);
      end Print_Open;

      --  The PDF itself to lp, with the pages as page-ranges.
      function Print_Document return Local.Outcome is
         Files : Hostkit.String_Vectors.Vector;
         Output : Unbounded_String;
         Ranges : constant String := (if Length (Job.Pages) = 0 then "" else Page_Ranges (Pages));
      begin
         if With_Marks then
            Files.Append (Item (Copy));
         else
            declare
               Input : aliased Viewer_Sources.File;
               Library : Pdflib.Contexts.Context;
               Doc : Pdflib.Documents.Document;
               Check : Local.Outcome;
            begin
               --  Still the file the state belongs to.
               Viewer_Copies.Open (Source, Value.Digest, Input, Library, Doc, Check, Repair => Value.Repair);
               if Check /= Local.Ready then
                  return Check;
               end if;
            end;
            Files.Append (Item (Source));
         end if;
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
         Result := Viewer_Copies.Write_Copy (Value, Source, Copy, Fills, Key);
      end if;
      if Result = Local.Ready then
         Result := (if As_Pictures (Value, Host) then Print_Open else Print_Document);
      end if;
      Ada.Directories.Delete_Tree (Folder);
      return Result;
   end Print;
end Viewer_Printing;
