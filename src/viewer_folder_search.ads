with Ada.Containers.Indefinite_Vectors;
with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Pdflib.Cancellation;
--  Searching the PDFs of a folder for a text: each one found in the folder and the folders inside it opened as pdflib
--  reads it, with the bundled standard fonts, and searched page by page, case and the spacing of white space
--  ignored. Runs on the writer task; nothing is written, and no file is opened with a password.
package Viewer_Folder_Search is
   --  At most this many PDFs are searched, the first in path order.
   Most_Files : constant := 500;
   --  At most this many hits are kept in all, and this many from one file.
   Most_Hits : constant := 200;
   Most_Per_File : constant := 20;
   --  Files larger than this many bytes are passed over.
   Largest_File : constant := 256 * 1024 * 1024;
   --  Folders further down than this are not looked in.
   Deepest : constant := 8;

   --  A place the text was found.
   --  @field Path The file's full path.
   --  @field Page The page, from 1.
   --  @field Found The text matched there, in UTF-8, as the page has it.
   type Hit is record
      Path : Ada.Strings.Unbounded.Unbounded_String;
      Page : Positive := 1;
      Found : Ada.Strings.Unbounded.Unbounded_String;
   end record;
   --  Hits in path order, and in page order within a file.
   package Hit_Vectors is new Ada.Containers.Vectors (Positive, Hit);

   --  What a search covered.
   --  @field Searched The PDFs searched.
   --  @field Skipped The PDFs that could not be searched: damaged, protected, too large or without text.
   --  @field Complete False when a bound stopped the search before every file and every hit was taken.
   type Summary is record
      Searched : Natural := 0;
      Skipped : Natural := 0;
      Complete : Boolean := True;
   end record;

   --  How a search ended.
   --  @enum Done Searched; the hits may be none.
   --  @enum No_Folder The folder does not exist or is not a folder.
   --  @enum Bad_Query The text is empty or longer than pdflib searches for.
   --  @enum Stopped Cancelled.
   type Outcome is (Done, No_Folder, Bad_Query, Stopped);

   --  Paths of files.
   package Path_Vectors is new Ada.Containers.Indefinite_Vectors (Positive, String);
   --  The PDFs of a folder and of the folders inside it, in the order Search takes them: a folder's own files by
   --  name, then its folders by name; at most Most_Files of them and Deepest levels down; links and hidden names
   --  passed over.
   --  @param Folder An existing folder's path.
   --  @param Files Receives the full paths.
   --  @param Complete Receives False when there were more, or a folder could not be read.
   procedure Collect (Folder : String; Files : out Path_Vectors.Vector; Complete : out Boolean);
   --  Searches every PDF in Folder and the folders inside it for Query.
   --  @param Folder The folder's path.
   --  @param Query The text, in UTF-8.
   --  @param Hits Receives where it was found.
   --  @param Covered Receives what was searched.
   --  @param Cancel Optional cancellation token.
   --  @return How the search ended.
   function Search
     (Folder, Query : String; Hits : out Hit_Vectors.Vector; Covered : out Summary;
      Cancel : Pdflib.Cancellation.Token_Access := null) return Outcome;
end Viewer_Folder_Search;
