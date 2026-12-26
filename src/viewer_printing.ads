with Ada.Strings.Unbounded;
with Hostkit;
with Hostkit.Host;
with Pdflib.Annotation_Copies;
with Pdflib.Page_Copies;
with Viewer_State;

--  Print a document. On Linux and macOS the PDF goes to CUPS's lp, so the printer's own
--  filters draw it at full quality: the document itself, or with marks a copy holding them as
--  annotations. An encrypted document cannot be handed to lp as it is, so its pages go as
--  pictures at Print_DPI. Windows has no program to hand a PDF to; there every page goes to the
--  printer as a picture through Hostkit.Printing. Arguments reach lp as a vector, never through
--  a shell. The source PDF is never written; temporary files are owner-only and deleted after
--  the job is handed over.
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
   type Options is record
      Printer : Ada.Strings.Unbounded.Unbounded_String;
      Pages : Ada.Strings.Unbounded.Unbounded_String;
      Copies : Positive := 1;
      Two_Sided : Boolean := False;
      Marks : Boolean := True;
   end record;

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
   --  @return The arguments, without the program.
   function Arguments
     (Job : Options; Title, Ranges : String; Files : Hostkit.String_Vectors.Vector)
      return Hostkit.String_Vectors.Vector;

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
   --  @return Ready when the printer's queue took the job; Needs_Password for an encrypted
   --  document that opens only with its password, which the caller holds in Viewer_Copies.Save_Key;
   --  Refused for a page list that does not read or a changed source; Failed otherwise.
   function Print
     (Value : Viewer_State.Snapshot; Source : String; Job : Options;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector; Title : String;
      Host : Hostkit.Host.Kind := Hostkit.Host.Current) return Viewer_State.Outcome;

   --  Whether a job goes as pictures rather than as a PDF.
   --  @param Value The document's state.
   --  @param Host The system.
   --  @return True on Windows and for encrypted documents.
   function As_Pictures (Value : Viewer_State.Snapshot; Host : Hostkit.Host.Kind) return Boolean;

end Viewer_Printing;
