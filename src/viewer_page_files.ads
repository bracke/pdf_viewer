with Imagelib;
with Viewer_Image_Files;
with Pdflib.Documents;
with Pdflib.Optional_Content;
with Viewer_Files;
with Viewer_State;

--  Save a page as a PNG image, or the whole document as an unchanged copy. Both
--  reopen the source without repair, check that it is still the file the state
--  belongs to, and go to a user-selected path through the same checks as other
--  exports. The source PDF is never written.
package Viewer_Page_Files is

   --  Resolution of an exported page.
   Export_DPI : constant := 150.0;

   --  The resolution page images are saved at unless the settings choose another.
   Default_DPI : constant := 150;

   --  Most pixels of an exported page; a larger page is exported at a lower resolution.
   Most_Pixels : constant := 16 * 1_024 * 1_024;

   --  Resolution at which a page fits Most_Pixels.
   --  @param Width Canonical width in points.
   --  @param Height Canonical height in points.
   --  @param Wanted The resolution asked for, such as Export_DPI or a printer's.
   --  @return At most Wanted; 0.0 for a page without area.
   function Resolution (Width, Height : Long_Float; Wanted : Long_Float := Export_DPI) return Long_Float;

   --  Render a page of an open document, highlights and local marks left out.
   --  @param Doc The document.
   --  @param Page Page number.
   --  @param Picture Receives the page as opaque RGBA.
   --  @param Ok Whether it rendered completely.
   --  @param Wanted The resolution asked for, lowered so the page fits Most_Pixels.
   --  @param Layers The layers switched in the tab, which replace the document's own settings.
   procedure Render
     (Doc : Pdflib.Documents.Document; Page : Positive; Picture : out Imagelib.Image; Ok : out Boolean;
      Wanted : Long_Float := Export_DPI;
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices)
     with Pre => Doc.Is_Open;

   --  Write one page as an image: PNG, JPEG or TIFF, as Path's ending names (Viewer_Image_Files).
   --  @param Store Private directory to protect.
   --  @param Value Frozen state of the document.
   --  @param Source Original PDF path.
   --  @param Path User-selected output ending in .png, .jpg, .jpeg, .tif or .tiff.
   --  @param Page Page number.
   --  @param DPI The resolution asked for, lowered so the page fits Most_Pixels.
   --  @param Replace Explicit overwrite approval.
   --  @param Permitted Session export authorization.
   --  @param Layers The layers switched in the tab, which replace the document's own settings.
   --  @return Ready, Exists without approval, Needs_Password for an encrypted document no held password
   --  opens, Refused (path, permission, repaired document, a missing page or another file) or Failed.
   function Save_Page
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String; Page : Positive;
      Replace, Permitted : Boolean; DPI : Viewer_Image_Files.Resolution := Default_DPI;
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices)
      return Viewer_State.Outcome;

   --  The most pages written as images at once.
   Most_Page_Files : constant := 10_000;

   --  Write every page as an image in the format Path's ending names, page N to Path with "-N" before its
   --  ending, as a split names its parts. Every path is checked before anything is written.
   --  @param Store Private directory to protect.
   --  @param Value Frozen state of the document.
   --  @param Source Original PDF path.
   --  @param Path User-selected output ending in .png, .jpg, .jpeg, .tif or .tiff.
   --  @param DPI The resolution asked for, lowered for each page so it fits Most_Pixels.
   --  @param Replace Explicit overwrite approval, for every page's file.
   --  @param Permitted Session export authorization.
   --  @param Layers The layers switched in the tab, which replace the document's own settings.
   --  @return Ready, Exists when a page's file exists without approval, Needs_Password for an encrypted
   --  document no held password opens, Refused (path, permission, repaired document, more than
   --  Most_Page_Files pages, a page that does not render or another file) or Failed.
   function Save_Pages
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String;
      Replace, Permitted : Boolean; DPI : Viewer_Image_Files.Resolution := Default_DPI;
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices)
      return Viewer_State.Outcome;

   --  Write the document's text, page after page, in the format Path's ending names (Viewer_Document_Files):
   --  UTF-8 text with a form feed between pages, or HTML, RTF or Word with paragraphs and headings. Hidden text
   --  and the text of annotations are left out; a page whose text cannot be read is left empty.
   --  @param Store Private directory to protect.
   --  @param Value Frozen state of the document.
   --  @param Source Original PDF path.
   --  @param Path User-selected output ending in .txt, .html, .htm, .rtf, .docx, .csv or .xlsx.
   --  @param Replace Explicit overwrite approval.
   --  @param Permitted Session export authorization.
   --  @param Layers The layers switched in the tab: text of a layer that is off is left out.
   --  @return Ready, Exists without approval, Needs_Password for an encrypted document no held password
   --  opens, Refused (path, permission, repaired document or another file) or Failed.
   function Save_Text
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String;
      Replace, Permitted : Boolean;
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices)
      return Viewer_State.Outcome;

   --  Write an unchanged copy of the document.
   --  @param Store Private directory to protect.
   --  @param Value Frozen state of the document.
   --  @param Source Original PDF path.
   --  @param Path User-selected output ending in .pdf.
   --  @param Replace Explicit overwrite approval.
   --  @return Ready, Exists without approval, Needs_Password for an encrypted document no held password
   --  opens, Refused (path, repaired document or another file) or Failed.
   function Save_As
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String;
      Replace : Boolean) return Viewer_State.Outcome;

   --  Write one attached file, decoded, without opening or running it.
   --  @param Store Private directory to protect.
   --  @param Value Frozen state of the document.
   --  @param Source Original PDF path.
   --  @param Path User-selected output with the attachment's own extension.
   --  @param Index The attachment, as Pdflib.Attachments numbers it.
   --  @param Extension The attachment's extension.
   --  @param Replace Explicit overwrite approval.
   --  @param Permitted Session export authorization.
   --  @return Ready, Exists without approval, Needs_Password for an encrypted document no held password
   --  opens, Refused (path, permission, repaired document, a missing attachment or another file) or Failed.
   function Save_Attachment
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String; Index : Positive;
      Extension : String; Replace, Permitted : Boolean) return Viewer_State.Outcome;
end Viewer_Page_Files;
