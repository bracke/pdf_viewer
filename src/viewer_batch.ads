with Pdflib.Archival_Copies;
with Pdflib.Cancellation;
with Pdflib.Page_Copies;
with Viewer_Stamp_Text;
with Viewer_Files;
--  Batch actions: one kind of copy made of every PDF in a folder and the folders inside it, found as folder search
--  finds them, each written into another folder under the same path below it. Runs on the writer task. Protected,
--  damaged and too large files are passed over and no file is ever replaced; the sources are never written.
package Viewer_Batch is
   --  The copy made of each file.
   --  @enum PDF_A A PDF/A copy at the level the settings choose.
   --  @enum Smaller A smaller copy, pictures reduced.
   --  @enum Fast_Web_View A fast web view copy.
   --  @enum Flattened A copy with comments and form fields drawn into the pages.
   --  @enum Password_Protected A copy with the passwords Viewer_Copies.New_Key and New_Owner_Key hold, the same
   --  for every file; they are wiped when the batch ends.
   --  @enum Watermarked A copy with a text stamped on every page.
   type Action is (PDF_A, Smaller, Fast_Web_View, Flattened, Password_Protected, Watermarked);
   --  What a batch did.
   --  @field Written The copies written.
   --  @field Refused The files a copy of this kind cannot be made of, such as a document PDF/A cannot fix.
   --  @field Skipped The files passed over: protected, damaged, too large, or whose copy is already there.
   --  @field Complete False when a bound of the folder walk left files out.
   type Summary is record
      Written : Natural := 0;
      Refused : Natural := 0;
      Skipped : Natural := 0;
      Complete : Boolean := True;
   end record;
   --  How a batch ended.
   --  @enum Done Every file was taken; the copies may be none.
   --  @enum No_Folder The folder does not exist or is not a folder.
   --  @enum Bad_Target The target is empty, the folder itself, a file, or cannot be made.
   --  @enum Stopped Cancelled between two files.
   type Outcome is (Done, No_Folder, Bad_Target, Stopped);
   --  Makes a copy of each PDF in Folder and the folders inside it in Target, under its path below Folder. Target
   --  is made when it does not exist; files already below Target are not taken.
   --  @param Store Private directory to protect.
   --  @param Folder The folder to take the files from.
   --  @param Target The folder to write the copies to.
   --  @param Fonts The standard font directory.
   --  @param Kind The copy made.
   --  @param Part For PDF_A, the level.
   --  @param Stamp For Watermarked, the text and where it goes.
   --  @param Fonts_For_Stamp For Watermarked, fonts for text Helvetica cannot draw (Viewer_Stamp_Text).
   --  @param Shrink For Smaller, the pixels per inch pictures are scaled down to.
   --  @param Quality For Smaller, the JPEG quality of pictures written as JPEG.
   --  @param Covered Receives what was done.
   --  @param Cancel Optional cancellation token.
   --  @return How the batch ended.
   function Run
     (Store : Viewer_Files.Owner; Folder, Target, Fonts : String; Kind : Action;
      Part : Pdflib.Archival_Copies.Level; Covered : out Summary;
      Stamp : Pdflib.Page_Copies.Stamping := (others => <>);
      Fonts_For_Stamp : Viewer_Stamp_Text.Font_Lists.Vector := Viewer_Stamp_Text.Font_Lists.Empty_Vector;
      Shrink : Positive := 150; Quality : Positive := 75;
      Cancel : Pdflib.Cancellation.Token_Access := null) return Outcome;
end Viewer_Batch;
