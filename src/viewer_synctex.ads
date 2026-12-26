with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
--  SyncTeX: links between places on PDF pages and lines of the TeX sources
--  that produced them, read from the .synctex or .synctex.gz file a TeX
--  engine writes next to the PDF.
package Viewer_SyncTeX is
   --  Largest SyncTeX file read, compressed or not.
   Most_Input_Bytes : constant := 16 * 1024 * 1024;
   --  Largest decompressed SyncTeX text.
   Most_Text_Bytes : constant := 128 * 1024 * 1024;
   --  Most records kept from one file.
   Most_Records : constant := 2_000_000;
   --  A place in a source file.
   --  @field File Source path as the TeX engine wrote it; empty for none.
   --  @field Line Line number, counted from 1; 0 for none.
   type Source is record
      File : Ada.Strings.Unbounded.Unbounded_String;
      Line : Natural := 0;
   end record;
   --  A place on a page, in PDF points from the page's top-left corner.
   --  @field Page Physical page; 0 for none.
   --  @field X Distance from the left edge.
   --  @field Y Distance from the top edge.
   type Location is record
      Page : Natural := 0;
      X, Y : Long_Float := 0.0;
   end record;
   --  Records read from one SyncTeX file.
   type Index is private;
   --  The SyncTeX file of a PDF: its .synctex.gz, else its .synctex.
   --  @param Pdf_Path The PDF.
   --  @return Path of the file, or empty when neither exists.
   function Sidecar (Pdf_Path : String) return String;
   --  Read SyncTeX text.
   --  @param Text The whole uncompressed file.
   --  @param Item The records found.
   --  @param Valid False when Text is not SyncTeX or holds too many records.
   procedure Parse (Text : String; Item : out Index; Valid : out Boolean);
   --  Read a SyncTeX file, decompressing a gzip one.
   --  @param Path File to read.
   --  @param Item The records found.
   --  @param Valid False when the file is missing, too large or not SyncTeX.
   procedure Load (Path : String; Item : out Index; Valid : out Boolean);
   --  The source line that produced a point on a page: the innermost box
   --  holding it, else the nearest point record on the page.
   --  @param Item Records of the document.
   --  @param Place Point on a page.
   --  @return The line, or Line = 0 when the page has no records.
   function Inverse (Item : Index; Place : Location) return Source;
   --  Where a source line ended up: its first record, else that of the
   --  nearest later line of the same file.
   --  @param Item Records of the document.
   --  @param File Source path, matched in full or by its trailing components. Of several inputs it matches,
   --  the one with the most matching components is searched; of equals, the one read first.
   --  @param Line Line number.
   --  @return The place, or Page = 0 when the file has no records there.
   function Forward (Item : Index; File : String; Line : Positive) return Location;
   --  Read a forward-search target written as LINE:FILE.
   --  @param Value The target.
   --  @param File The source path.
   --  @param Line The line number; 0 when Value is malformed.
   procedure Split_Target (Value : String; File : out Ada.Strings.Unbounded.Unbounded_String; Line : out Natural);
private
   type Record_Kind is (Box, Point);
   type Node is record
      Kind : Record_Kind := Point;
      Page : Positive := 1;
      Tag : Positive := 1;
      Line : Natural := 0;
      X, Y, Width, Height, Depth : Long_Float := 0.0;
   end record;
   package Nodes is new Ada.Containers.Vectors (Positive, Node);
   package Names is new Ada.Containers.Vectors (Positive, Ada.Strings.Unbounded.Unbounded_String,
                                                Ada.Strings.Unbounded."=");
   type Index is record
      Inputs : Names.Vector;
      Records : Nodes.Vector;
   end record;
end Viewer_SyncTeX;
