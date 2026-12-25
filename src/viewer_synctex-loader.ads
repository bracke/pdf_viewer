--  Read SyncTeX files on a task of their own, so the GUI never waits on
--  one, and keep the records of the most recent document.
package Viewer_SyncTeX.Loader is
   --  @enum Absent The document has no SyncTeX file.
   --  @enum Loading It is being read.
   --  @enum Ready Its records can be searched.
   --  @enum Failed It could not be read.
   type State is (Absent, Loading, Ready, Failed);
   --  Start reading the SyncTeX file of a PDF unless it is already read
   --  and unchanged since. The call never waits.
   --  @param Pdf_Path The PDF.
   --  @return Where reading stands for Pdf_Path.
   function Request (Pdf_Path : String) return State;
   --  The source line under a point, as Viewer_SyncTeX.Inverse.
   --  @param Pdf_Path The PDF; the records of another give no line.
   --  @param Place Point on a page.
   --  @return The line, or Line = 0.
   function Inverse (Pdf_Path : String; Place : Location) return Source;
   --  Where a source line is, as Viewer_SyncTeX.Forward.
   --  @param Pdf_Path The PDF; the records of another give no place.
   --  @param File Source path.
   --  @param Line Line number.
   --  @return The place, or Page = 0.
   function Forward (Pdf_Path, File : String; Line : Positive) return Location;
end Viewer_SyncTeX.Loader;
