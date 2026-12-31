with Ada.Containers.Indefinite_Vectors;
with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Pdflib.Display_Lists;
with Pdflib.Text;

--  A document's text as a word processor or browser reads it, written as HTML, RTF or Word (.docx), chosen by the
--  file's ending, or as plain text. From the lines and glyphs pdflib extracts it recovers headings and paragraphs,
--  each run of text in its font's family, weight, slant, size and colour, tables of aligned cells, pages set in two
--  columns, and the pictures placed on the page where they stand. Its tables also go to a spreadsheet, as CSV or
--  Excel (.xlsx).
package Viewer_Document_Files is

   --  A text file format.
   --  @enum Plain UTF-8 text, a form feed between pages.
   --  @enum HTML A web page: headings, paragraphs, tables and pictures, a rule between pages.
   --  @enum RTF Rich text: as HTML, page breaks between pages.
   --  @enum DOCX A Word document (Office Open XML): as RTF.
   --  @enum CSV A spreadsheet's comma-separated values (RFC 4180, UTF-8): a table's cells as cells, each other
   --  block as a row of one cell, an empty row between pages.
   --  @enum XLSX An Excel workbook (Office Open XML): as CSV, a sheet for each page.
   type Text_Format is (Plain, HTML, RTF, DOCX, CSV, XLSX);

   --  The spreadsheet formats, which keep no pictures.
   subtype Sheet_Format is Text_Format range CSV .. XLSX;

   --  Whether a path ends in .txt, .html, .htm, .rtf, .docx, .csv or .xlsx, in any case.
   --  @param Path The path.
   --  @return True for one of them.
   function Is_Text_Path (Path : String) return Boolean;

   --  The format a path's ending names.
   --  @param Path A path for which Is_Text_Path holds.
   --  @return Its format.
   function Format_Of (Path : String) return Text_Format
   with Pre => Is_Text_Path (Path);

   --  The kind of family a font falls back to where its own is missing.
   --  @enum Sans Without serifs.
   --  @enum Serif With serifs.
   --  @enum Mono Every letter as wide.
   type Family_Kind is (Sans, Serif, Mono);

   --  The longest family name kept.
   Family_Length : constant := 40;

   --  How a run of text is set.
   --  @field Family The font's family: its name before a style suffix ("Helvetica" of "Helvetica-Bold").
   --  @field Family_Last The family's length; 0 when it has none.
   --  @field Kind Its fallback.
   --  @field Bold Whether it is bold.
   --  @field Italic Whether it is italic.
   --  @field Size Its size in points.
   --  @field Red Its colour's red, 0 .. 255 (with Green and Blue).
   --  @field Green Green.
   --  @field Blue Blue.
   type Run_Style is record
      Family      : String (1 .. Family_Length) := [others => ' '];
      Family_Last : Natural range 0 .. Family_Length := 0;
      Kind        : Family_Kind := Sans;
      Bold        : Boolean := False;
      Italic      : Boolean := False;
      Size        : Long_Float := 12.0;
      Red         : Natural range 0 .. 255 := 0;
      Green       : Natural range 0 .. 255 := 0;
      Blue        : Natural range 0 .. 255 := 0;
   end record;

   --  A run of text in one style.
   --  @field Style How it is set.
   --  @field Text The text.
   type Text_Run (Length : Natural) is record
      Style : Run_Style;
      Text  : Wide_Wide_String (1 .. Length);
   end record;

   package Run_Vectors is new Ada.Containers.Indefinite_Vectors (Positive, Text_Run);

   --  What a block is.
   --  @enum Paragraph Body text.
   --  @enum Heading A line set clearly larger than the page's body text.
   --  @enum Title A line set much larger: at least 1.6 times the body text.
   --  @enum Page_Break The start of the next page.
   --  @enum Table_Start A table begins: its Rows and Columns; its cells follow, row by row.
   --  @enum Table_Cell One cell: its Row and Column, its runs.
   --  @enum Table_End The table ends.
   --  @enum Picture A picture: Image.
   type Block_Kind is (Paragraph, Heading, Title, Page_Break, Table_Start, Table_Cell, Table_End, Picture);

   --  A block of the document.
   --  @field Kind What it is.
   --  @field First_Run Its first run in the document's Runs (with Last_Run).
   --  @field Last_Run Its last run; below First_Run when it has none.
   --  @field Rows Table_Start: the table's rows.
   --  @field Columns Table_Start: its columns.
   --  @field Row Table_Cell: its row, from 1.
   --  @field Column Table_Cell: its column, from 1.
   --  @field Image Picture: its picture in the document's Pictures.
   type Block is record
      Kind      : Block_Kind := Paragraph;
      First_Run : Positive := 1;
      Last_Run  : Natural := 0;
      Rows      : Natural := 0;
      Columns   : Natural := 0;
      Row       : Natural := 0;
      Column    : Natural := 0;
      Image     : Natural := 0;
   end record;

   package Block_Vectors is new Ada.Containers.Vectors (Positive, Block);

   --  A picture cut from a page.
   --  @field PNG Its pixels as a PNG file.
   --  @field Pixel_Width Its width in pixels (with Pixel_Height).
   --  @field Pixel_Height Its height in pixels.
   --  @field Left Where it stands, in points from the left edge of the page as shown (with Top).
   --  @field Top In points from the page's top edge.
   --  @field Width Its width in points (with Height).
   --  @field Height Its height in points.
   type Picture_Data is record
      PNG          : Ada.Strings.Unbounded.Unbounded_String;
      Pixel_Width  : Positive := 1;
      Pixel_Height : Positive := 1;
      Left         : Long_Float := 0.0;
      Top          : Long_Float := 0.0;
      Width        : Long_Float := 1.0;
      Height       : Long_Float := 1.0;
   end record;

   package Picture_Vectors is new Ada.Containers.Vectors (Positive, Picture_Data);

   package Column_Vectors is new Ada.Containers.Vectors (Positive, Positive);

   --  A document's blocks, their runs and pictures, and each page's columns.
   --  @field Blocks The blocks in reading order, page breaks between pages.
   --  @field Runs The blocks' runs.
   --  @field Pictures The pictures.
   --  @field Columns Each page's columns: 1 or 2.
   type Document is record
      Blocks   : Block_Vectors.Vector;
      Runs     : Run_Vectors.Vector;
      Pictures : Picture_Vectors.Vector;
      Columns  : Column_Vectors.Vector;
   end record;

   --  Adds a page. Lines go into one paragraph while they are of a size and the gap between them is less than 0.8 of
   --  a line; a line ending in a hyphen is joined to the next without it. Two or more successive rows of two or more
   --  cells, as many in each and lined up, are a table: a row is lines side by side, its cells parts of them set
   --  apart by more than one and a half times their height. A page with at least three lines wholly on each side
   --  of its middle, and few across it, has two columns. Each picture comes before the first row below its top.
   --  @param List The page's display list, as built for Data.
   --  @param Data The page's text.
   --  @param Pictures The page's pictures.
   --  @param Item The document; a page break first unless the page is its first.
   procedure Add_Page
     (List : Pdflib.Display_Lists.Display_List; Data : Pdflib.Text.Extracted_Text;
      Pictures : Picture_Vectors.Vector; Item : in out Document)
   with Pre => List.Is_Built;

   --  Adds a page without text or pictures.
   --  @param Item The document; a page break first unless the page is its first.
   procedure Add_Empty_Page (Item : in out Document);

   --  A block's text: its runs' text joined.
   --  @param Item The document.
   --  @param Part One of its blocks.
   --  @return The text; "" for a block without runs.
   function Text_Of (Item : Document; Part : Block) return Wide_Wide_String;

   --  The document written in a format.
   --  @param Item The document.
   --  @param Format The format; not Plain.
   --  @param Title The document's name, for HTML's title.
   --  @param Ok False when the file cannot be made.
   --  @return The file's bytes.
   function Written (Item : Document; Format : Text_Format; Title : String; Ok : out Boolean) return String
   with Pre => Format /= Plain;

end Viewer_Document_Files;
