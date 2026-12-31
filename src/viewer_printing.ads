with Ada.Strings.Unbounded;
with Hostkit;
with Hostkit.Host;
with Hostkit.Printing;
with Pdflib.Annotation_Copies;
with Pdflib.Optional_Content;
with Pdflib.Page_Copies;
with Viewer_State;

--  Print a document. On Linux and macOS the PDF goes to CUPS's lp, so the printer's own
--  filters draw it at full quality: the document itself, or with marks a copy holding them as
--  annotations. An encrypted document cannot be handed to lp as it is, so its pages go as
--  pictures at Print_DPI. Windows has no program to hand a PDF to; there every page goes to the
--  printer as a picture through Hostkit.Printing. The paper, orientation, scaling and pages per
--  sheet go to lp as its options. Where lp cannot be told the layout, the viewer puts each side of
--  a sheet together itself as one picture (Viewer_Print_Sheets): on Windows, and for booklets,
--  whose page order lp has no option for. lp's number-up counts the sheets' pages, so a page
--  list printed several to a sheet goes as a PDF of just those pages instead of page-ranges.
--  Arguments reach lp as a vector, never through a shell. The source PDF is never written;
--  temporary files are owner-only and deleted after the job is handed over.
package Viewer_Printing is

   --  Resolution of a page printed as a picture.
   Print_DPI : constant := 300.0;

   --  Most copies of one job.
   Most_Copies : constant := 99;

   --  Most bytes read from lp or lpstat.
   Most_Output : constant := 65_536;

   --  Seconds lp or lpstat may take before it is stopped.
   Most_Seconds : constant := 60.0;

   --  The program jobs are handed to, and the one that lists printers. Tests replace them.
   Spooler : Ada.Strings.Unbounded.Unbounded_String := Ada.Strings.Unbounded.To_Unbounded_String ("lp");
   Lister : Ada.Strings.Unbounded.Unbounded_String := Ada.Strings.Unbounded.To_Unbounded_String ("lpstat");

   --  What the user chose in the print dialog.
   --  @field Printer The printer's name; empty for the system's default.
   --  @field Pages A page list such as "1-3,7"; empty for every page.
   --  @field Copies How many copies.
   --  @field Two_Sided Print on both sides, turning on the long edge.
   --  @field Marks Print the marks, filled-in fields and annotation changes too.
   --  @field Paper The paper; Printer_Paper keeps the printer's own.
   --  @field Orientation Portrait or landscape; Printer_Orientation decides from the pages.
   --  @field Actual_Size Print a page alone on its sheet at its own size instead of fitted.
   --  @field Per_Sheet Pages on one side of a sheet, one of Viewer_Print_Layout.Per_Sheet_Choices.
   --  @field Booklet Print a booklet: two pages a side, both sides, ordered for folding.
   type Options is record
      Printer : Ada.Strings.Unbounded.Unbounded_String;
      Pages : Ada.Strings.Unbounded.Unbounded_String;
      Copies : Positive := 1;
      Two_Sided : Boolean := False;
      Marks : Boolean := True;
      Paper : Hostkit.Printing.Paper_Size := Hostkit.Printing.Printer_Paper;
      Orientation : Hostkit.Printing.Paper_Orientation := Hostkit.Printing.Printer_Orientation;
      Actual_Size : Boolean := False;
      Per_Sheet : Positive := 1;
      Booklet : Boolean := False;
   end record;

   --  What a job hands lp: the PDF, each page as a picture, or sheets the viewer put together.
   type File_Kind is (Document_File, Page_Pictures, Sheet_Pictures);

   --  Pages on one side of a sheet: 2 for a booklet, and 1 for a count the dialog does not offer.
   --  @param Job The options.
   --  @return The count.
   function Sheet_Count (Job : Options) return Positive;

   --  Whether the viewer puts the sheets together itself: on Windows, which takes only pictures,
   --  and for booklets, whose page order lp cannot be told.
   --  @param Job The options.
   --  @param Host The system.
   --  @return True when sheets are put together here.
   function As_Sheets (Job : Options; Host : Hostkit.Host.Kind) return Boolean;

   --  CUPS's name of a paper.
   --  @param Paper The paper.
   --  @return The media name; empty for the printer's own.
   function Media_Name (Paper : Hostkit.Printing.Paper_Size) return String;

   --  The printers lpstat -e lists, one name a line.
   --  @param Output What lpstat printed.
   --  @return The names, without blank lines or duplicates.
   function Destinations (Output : String) return Hostkit.String_Vectors.Vector;

   --  The default printer lpstat -d names in the C locale.
   --  @param Output What lpstat printed.
   --  @return The name after "system default destination: ", or empty when there is none.
   function Default_Of (Output : String) return String;

   --  The printers of this system and its default.
   --  @param Names Receives the printers.
   --  @param Default Receives the default printer, or empty.
   procedure Find_Printers
     (Names : out Hostkit.String_Vectors.Vector; Default : out Ada.Strings.Unbounded.Unbounded_String);

   --  The pages a job prints.
   --  @param Job The options.
   --  @param Count The document's page count.
   --  @param Pages Receives the pages in order.
   --  @return False for a page list that does not read.
   function Chosen
     (Job : Options; Count : Positive; Pages : out Pdflib.Page_Copies.Choice_Vectors.Vector) return Boolean;

   --  The pages as lp's page-ranges option.
   --  @param Pages The pages.
   --  @return The page numbers joined by commas.
   function Page_Ranges (Pages : Pdflib.Page_Copies.Choice_Vectors.Vector) return String;

   --  lp's arguments for a job.
   --  @param Job The options.
   --  @param Title The job's name in the queue.
   --  @param Ranges page-ranges, or empty for every page given.
   --  @param Files What to print: a PDF, or page pictures in order.
   --  @param Kind What Files are. Sheets already have their layout, so only the paper, the sides
   --  and fitting to the page are asked for.
   --  @return The arguments, without the program.
   function Arguments
     (Job : Options; Title, Ranges : String; Files : Hostkit.String_Vectors.Vector;
      Kind : File_Kind := Document_File) return Hostkit.String_Vectors.Vector;

   --  Run a program in the C locale, read what it prints, and wait for it, stopping it after
   --  Most_Seconds.
   --  @param Program Program to start.
   --  @param Arguments Its arguments.
   --  @param Output Receives at most Most_Output bytes of its output.
   --  @return Whether it started and exited with status 0.
   function Run
     (Program : String; Arguments : Hostkit.String_Vectors.Vector;
      Output : out Ada.Strings.Unbounded.Unbounded_String) return Boolean;

   --  Print a document.
   --  @param Value The document's state; its fingerprint must still match Source.
   --  @param Source The document's path.
   --  @param Job The options.
   --  @param Fills Field values entered in the tab.
   --  @param Title The job's name in the queue.
   --  @param Host The system, which decides how the pages travel.
   --  @param Layers The layers switched in the tab: the pages are printed from a copy that starts with them.
   --  @return Ready when the printer's queue took the job; Needs_Password for an encrypted
   --  document that opens only with its password, which the caller holds in Viewer_Copies.Save_Key;
   --  Refused for a page list that does not read or a changed source; Failed otherwise.
   function Print
     (Value : Viewer_State.Snapshot; Source : String; Job : Options;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector; Title : String;
      Host : Hostkit.Host.Kind := Hostkit.Host.Current;
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices)
      return Viewer_State.Outcome;

   --  Whether a job goes as pictures rather than as a PDF.
   --  @param Value The document's state.
   --  @param Host The system.
   --  @return True on Windows and for encrypted documents.
   function As_Pictures (Value : Viewer_State.Snapshot; Host : Hostkit.Host.Kind) return Boolean;

end Viewer_Printing;
