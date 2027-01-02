with Ada.Containers.Indefinite_Vectors;
with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Viewer_Files;
with Guikit.Draw;

--  Bounded TOML preferences and recent paths.
package Viewer_Settings is
   --  Language selection.
   --  @enum Automatic Use system preferences.
   --  @enum English English.
   --  @enum German German.
   --  @enum Danish Danish.
   --  @enum French French.
   --  @enum Spanish Spanish.
   --  @enum Swedish Swedish.
   --  @enum Norwegian Norwegian Bokmål.
   --  @enum Dutch Dutch.
   --  @enum Italian Italian.
   --  @enum Portuguese Portuguese.
   --  @enum Finnish Finnish.
   --  @enum Hebrew Hebrew, laid out right to left.
   --  @enum Persian Persian, laid out right to left.
   --  @enum Urdu Urdu, laid out right to left.
   --  @enum Yiddish Yiddish, laid out right to left.
   --  @enum Arabic Arabic, laid out right to left; last, so cycling ends on a right-to-left language.
   type Language is
     (Automatic, English, German, Danish, French, Spanish, Swedish, Norwegian, Dutch, Italian, Portuguese, Finnish,
      Hebrew, Persian, Urdu, Yiddish, Arabic);
   --  Assignable reader shortcuts.
   --  @enum Unassigned No action.
   --  @enum Open_File Choose a document.
   --  @enum Search Find text.
   --  @enum Bookmark Add bookmark.
   --  @enum Add_Note Add note.
   --  @enum Highlight Mark selected text.
   --  @enum Show_Marks Browse marks.
   --  @enum Export_JSON Write JSON.
   --  @enum Export_MD Write Markdown.
   --  @enum Export_PDF Save a copy of the PDF with the marks as annotations.
   --  @enum Export_Page Save the current page as a PNG image.
   --  @enum Export_All_Pages Save every page as a PNG image.
   --  @enum Export_Text Save the document's text as a plain text file.
   --  @enum Save_Copy Save an unchanged copy of the PDF.
   --  @enum Save_Attachment Save the selected attached file.
   --  @enum Trust_Certificate Trust the certificates of a file for signature checks.
   --  @enum Trusted_List List the trusted certificates and remove one.
   --  @enum Forget_Trust Stop trusting every certificate.
   --  @enum Information Show file information.
   --  @enum Actual_Size Actual Size command.
   --  @enum Zoom_Percent Zoom Percent command.
   --  @enum Toggle_Cover Toggle Cover command.
   --  @enum Show_Results Show Results command.
   --  @enum Show_Outline Show Outline command.
   --  @enum Show_Annotations Show Annotations command.
   --  @enum Show_Local Show Local command.
   --  @enum Show_Thumbnails Show Thumbnails command.
   --  @enum Fit_Page Fit Page command.
   --  @enum Fit_Width Fit Width command.
   --  @enum Larger Larger command.
   --  @enum Smaller Smaller command.
   --  @enum Rotate_Left Rotate Left command.
   --  @enum Rotate_Right Rotate Right command.
   --  @enum Go_To Go To command.
   --  @enum Go_Back Go Back command.
   --  @enum Go_Forward Go Forward command.
   --  @enum Next_Page Next Page command.
   --  @enum Previous_Page Previous Page command.
   --  @enum Next_Tab Next Tab command.
   --  @enum Previous_Tab Previous Tab command.
   --  @enum Close_Tab Close Tab command.
   --  @enum Switch_Mode Switch Mode command.
   --  @enum Toggle_Sidebar Toggle Sidebar command.
   --  @enum Full_Screen Full Screen command.
   --  @enum Focus Focus command.
   --  @enum Next_Match Next Match command.
   --  @enum Previous_Match Previous Match command.
   --  @enum Copy_Selection Copy Selection command.
   --  @enum Select_Page Select Page command.
   --  @enum Change_Theme Change Theme command.
   --  @enum Change_Language Change Language command.
   --  @enum Recent_Files Recent Files command.
   --  @enum Reload Reload command.
   --  @enum Toggle_Reload Toggle automatic reloading of changed files.
   --  @enum Toggle_Dark Toggle dark page colours.
   --  @enum Present Start or stop a presentation.
   --  @enum Measure Measure distances on the page.
   --  @enum Magnify Show a magnifying lens at the pointer.
   --  @enum Read_Aloud Read pages aloud.
   --  @enum Reflow_View Show the page's text rewrapped to the window.
   --  @enum Save_Flattened Save a copy whose annotations and form fields are part of its pages.
   --  @enum Save_Linearized Save a copy laid out for fast web view, its first page first.
   --  @enum Save_Summary Save a summary of the comments, page by page, as a new PDF.
   --  @enum Save_Summary_Pages Save the pages, each followed by the summary of its comments, as a new PDF.
   --  @enum Save_Archival Save a copy that meets the PDF/A level chosen in the settings, for archiving.
   --  @enum Check_Archival Check whether the document meets the chosen PDF/A level, and what keeps it from it.
   --  @enum Check_Accessibility Check the document against the accessibility rules of PDF/UA-1 that can be judged
   --  from the file.
   --  @enum Save_Accessible Save a copy with the language, the title shown, and alternative text for the pictures
   --  and formulas without it, each asked for in turn.
   --  @enum Save_Properties Save a copy with another title, author, subject or keywords, each asked for in turn.
   --  @enum Pictures_To_PDF Make a new PDF with a page for each picture of a folder, or for one picture, and open it.
   --  @enum Attach_File Save a copy with a file attached, and a description for it.
   --  @enum Set_Page_Labels Save a copy with other page labels, such as i, ii for the first pages, or none.
   --  @enum Add_Link Save a copy with a link over the selected text, or over an area clicked at two corners, to a
   --  page or a web address.
   --  @enum Add_Text_Field Save a copy with a new text field over an area clicked at two corners, named as asked.
   --  @enum Add_Check_Box Save a copy with a new check box over an area clicked at two corners, named as asked.
   --  @enum Add_Radio_Button Save a copy with a new group of radio buttons, each over an area clicked at two corners,
   --  with the choice it stands for.
   --  @enum Add_Drop_Down Save a copy with a new drop-down list of the options given, over an area clicked at two
   --  corners.
   --  @enum Add_Signature_Field Save a copy with a new empty signature field over an area clicked at two corners.
   --  @enum Remove_Attachment Save a copy without the attached file chosen in Details.
   --  @enum Search_Folder Search the PDFs of a folder for a text, and open one where it was found.
   --  @enum Batch_Copies Make one kind of copy of every PDF in a folder, into another folder.
   --  @enum Copy_Region Copy a part of the page as an image.
   --  @enum Split_View Show two tabs side by side.
   --  @enum Draw_Ink Draw freehand on the page.
   --  @enum Draw_Rectangle Draw rectangles on the page.
   --  @enum Draw_Ellipse Draw ellipses on the page.
   --  @enum Add_Text_Box Write text in a box on the page.
   --  @enum Draw_Line Draw straight lines on the page.
   --  @enum Draw_Arrow Draw arrows on the page.
   --  @enum Draw_Highlighter Choose the highlighter pen: a wide, see-through freehand stroke.
   --  @enum Draw_Polygon Draw a polygon corner by corner.
   --  @enum Add_Stamp Place a stamp with its text in a box drawn on the page.
   --  @enum Adjust_Drawings Move, resize or remove drawings on the page.
   --  @enum Pen_Color Change the colour of new drawings.
   --  @enum Pen_Width Change the line width of new drawings.
   --  @enum Undo_Mark Undo the last change to the marks or to the document's own annotations.
   --  @enum Redo_Mark Make the last undone change to the marks or annotations again.
   --  @enum Edit_Annotation Give the selected annotation of the document new text in copies.
   --  @enum Remove_Annotation Leave the selected annotation of the document out of copies.
   --  @enum Restore_Annotation Keep the selected annotation of the document as it is in copies.
   --  @enum New_Window Open another window.
   --  @enum Move_To_Window Move the current tab into a window of its own.
   --  @enum Close_Window Close the current window and its tabs.
   --  @enum Move_Tab_Left Move the current tab one place towards the start of the tab bar.
   --  @enum Move_Tab_Right Move the current tab one place towards the end of the tab bar.
   --  @enum Recolour_Annotation Give the selected annotation of the document the pen colour in copies.
   --  @enum Retarget_Link Send the link chosen in Details to another page or web address in copies.
   --  @enum Reply_Comment Answer the note chosen among the local marks, or the comment chosen in Details, with a
   --  reply kept as a note of its own.
   --  @enum Set_Note_Icon Move the chosen note's icon on: comment, key, note, help, new paragraph, paragraph, insert.
   --  @enum Sort_Comments Move the order of the comments in Details and Annotations on: page order, author, date,
   --  kind, status.
   --  @enum Filter_Comments List in Details and Annotations only the comments whose kind, author, status or text
   --  holds the words given; empty words list them all.
   --  @enum Set_Review_Status Move the chosen comment's review status on: accepted, rejected, cancelled, completed,
   --  cleared.
   --  @enum Arrange_Pages Save chosen pages, in the order given, as a new PDF.
   --  @enum Merge_PDF Save the document with another PDF appended as a new PDF.
   --  @enum Save_In_Place Write the marks, fields and annotation changes into the PDF itself.
   --  @enum Save_Pages_In_Place Rewrite the PDF itself with its pages in their new order, left-out pages gone.
   --  @enum Crop_Pages Mark a crop box on pages for new PDFs.
   --  @enum Remove_Crops Forget every crop box.
   --  @enum Add_Outline_Entry Add an outline entry for the current page for new PDFs.
   --  @enum Rename_Outline_Entry Rename the chosen outline entry for new PDFs.
   --  @enum Remove_Outline_Entry Remove the chosen outline entry for new PDFs.
   --  @enum Point_Outline_Entry Point the chosen outline entry at the current page, for new PDFs.
   --  @enum Turn_Page_In_Copies Turn the current page a quarter clockwise in new PDFs.
   --  @enum Leave_Out_Page Leave the current page out of new PDFs, or keep it again.
   --  @enum Insert_Blank_Page Put a blank page after the current page in new PDFs.
   --  @enum Remove_Blank_Pages Take away the blank pages after the current page.
   --  @enum Split_PDF Save the document's pages as several new PDFs.
   --  @enum Toggle_System_Trust Toggle trusting this computer's certificate authorities for signatures.
   --  @enum Check_Online Fetch revocation data for the document's trusted signers.
   --  @enum Toggle_Auto_Revocation Toggle fetching revocation data whenever a signed document is checked.
   --  @enum Print_Document Print the document, choosing the printer, pages and copies.
   --  @enum Compare_Documents Compare the document's words with another version of it.
   --  @enum Play_Media Play the chosen sound or video, or the first on the page.
   --  @enum Pause_Media Pause or resume the sound or video playing.
   --  @enum Stop_Media Stop the sound or video playing.
   --  @enum Redact_Areas Mark areas of pages whose content a redacted copy removes.
   --  @enum Remove_Redactions Forget every area marked for redaction.
   --  @enum Save_Redacted Save a copy with what lies under the marked areas removed.
   --  @enum Save_Smaller Save a smaller copy, with pictures scaled down to what the pages need.
   --  @enum Save_Smaller_Lossless Save a smaller copy whose pictures keep every pixel.
   --  @enum Sign_Copy Save a copy signed with the key of a PKCS#12 file.
   --  @enum Protect_Copy Save a copy that opens with a new password and keeps its permissions with another.
   --  @enum Unprotect_Copy Save a copy of an encrypted document without its password.
   --  @enum Stamp_Footer Save a copy with a footer, such as page numbers, on every page.
   --  @enum Stamp_Header Save a copy with a header on every page.
   --  @enum Stamp_Watermark Save a copy with a faint watermark across every page.
   --  @enum Stamp_Bates Save a copy with Bates numbers in the corner of every page.
   --  @enum Stamp_Picture Save a copy with a picture, such as a logo or a signature, in a box drawn on a page.
   --  @enum Sign_With_Picture Put the signature picture where the page is clicked next, as a mark.
   --  @enum Choose_Signature Choose the picture that Sign_With_Picture places.
   --  @enum Draw_Signature Draw a signature with the pen on the page; Enter keeps it as the signature picture.
   --  @enum Type_Signature Type a name to sign with, set as the signature picture in a flowing italic.
   --  @enum Export_Comments Save the marks as an XFDF or FDF file other PDF readers import.
   --  @enum Import_Comments Add the annotations of an XFDF or FDF file as marks.
   --  @enum Switch_Pane Work in the other pane of a split view.
   --  @enum Show_Settings Show the settings panel.
   --  @enum Reset_Settings Put every setting the settings panel shows back to its default.
   --  @enum Show_Overview Show or hide the page overview, a grid of every page's thumbnail.
   type Action is (Unassigned, Open_File, Search, Bookmark, Add_Note, Highlight, Show_Marks,
                   Export_JSON, Export_MD, Export_PDF, Export_Page, Export_All_Pages, Export_Text, Save_Copy,
                   Save_Attachment, Trust_Certificate, Trusted_List, Forget_Trust, Information,
                   Actual_Size, Zoom_Percent, Toggle_Cover, Show_Results,
                   Show_Outline, Show_Annotations, Show_Local, Show_Thumbnails,
                   Fit_Page, Fit_Width, Larger, Smaller,
                   Rotate_Left, Rotate_Right, Go_To, Go_Back,
                   Go_Forward, Next_Page, Previous_Page, Next_Tab,
                   Previous_Tab, Close_Tab, Switch_Mode, Toggle_Sidebar,
                   Full_Screen, Focus, Next_Match, Previous_Match,
                   Copy_Selection, Select_Page, Change_Theme, Change_Language,
                   Recent_Files, Reload, Toggle_Reload, Toggle_Dark, Present, Measure, Magnify, Read_Aloud,
                   Copy_Region, Split_View, Draw_Ink, Draw_Highlighter, Draw_Rectangle, Draw_Ellipse, Add_Text_Box,
                   Draw_Line, Draw_Arrow, Draw_Polygon, Add_Stamp, Adjust_Drawings, Pen_Color, Pen_Width, Undo_Mark,
                   Redo_Mark, Edit_Annotation, Remove_Annotation, Restore_Annotation, New_Window, Move_To_Window,
                   Close_Window, Move_Tab_Left, Move_Tab_Right,
                   Recolour_Annotation, Retarget_Link, Reply_Comment, Set_Review_Status, Set_Note_Icon, Filter_Comments,
                   Sort_Comments,
                   Arrange_Pages,
                   Merge_PDF,
                   Save_In_Place,
                   Save_Pages_In_Place,
                   Crop_Pages, Remove_Crops, Add_Outline_Entry, Rename_Outline_Entry, Remove_Outline_Entry,
                   Point_Outline_Entry, Turn_Page_In_Copies, Leave_Out_Page, Toggle_System_Trust, Check_Online,
                   Toggle_Auto_Revocation, Print_Document, Compare_Documents, Play_Media, Pause_Media, Stop_Media,
                   Redact_Areas, Remove_Redactions, Save_Redacted, Save_Smaller, Save_Smaller_Lossless,
                   Sign_Copy, Switch_Pane, Show_Settings, Reset_Settings, Show_Overview, Insert_Blank_Page,
                   Remove_Blank_Pages, Split_PDF, Protect_Copy, Unprotect_Copy, Stamp_Footer, Stamp_Header,
                   Stamp_Watermark, Stamp_Bates, Stamp_Picture, Sign_With_Picture, Choose_Signature, Draw_Signature,
                   Type_Signature, Export_Comments,
                   Import_Comments, Reflow_View,
                   Save_Flattened, Save_Linearized, Save_Summary, Save_Summary_Pages, Save_Archival, Check_Archival,
                   Check_Accessibility, Save_Accessible,
                   Save_Properties, Pictures_To_PDF, Attach_File, Set_Page_Labels, Add_Link, Add_Text_Field,
                   Add_Check_Box, Add_Radio_Button, Add_Drop_Down, Add_Signature_Field, Remove_Attachment,
                   Search_Folder,
                   Batch_Copies);
   --  Primary modifier with digits 1 through 9, then Alt with letters A through Z.
   type Shortcuts is array (1 .. 35) of Action;
   --  Recent local paths.
   package Paths is new Ada.Containers.Indefinite_Vectors (Positive, String);
   --  Most windows and tabs a saved session keeps.
   Session_Windows : constant := 4;
   Session_Tabs : constant := 32;
   --  The longest signature picture path kept, in bytes of UTF-8.
   Longest_Signature : constant := 4_096;
   --  The open documents of one window when the viewer last quit.
   --  @field Files Tab paths in tab order.
   --  @field Active The selected tab, from 1, or 0 for none.
   type Saved_Window is record
      Files : Paths.Vector;
      Active : Natural range 0 .. Session_Tabs := 0;
   end record;
   --  Saved windows, the first being the one with the keyboard.
   package Window_Lists is new Ada.Containers.Vectors (Positive, Saved_Window);
   --  Window and reading defaults.
   --  @field Width Window width.
   --  @field Height Window height.
   --  @field Theme Guikit palette.
   --  @field Mode Default reader layout.
   --  @field Locale User language.
   --  @field Separate_Cover Show page one alone in facing mode.
   --  @field Auto_Reload Reopen a document when its file changes on disk.
   --  @field Dark_Pages Show pages with their lightness inverted.
   --  @field System_Trust Trust this computer's certificate authorities for signature checks.
   --  @field Auto_Revocation Fetch revocation data online whenever a signed document's signatures are checked,
   --  not only on request. Off unless the user turns it on.
   --  @field Advance_Seconds Seconds per page when a presentation advances by itself.
   --  @field Image_DPI The resolution pages are saved at as images, in dots per inch.
   --  @field Archival_Level The PDF/A level checked against and written: 1 to 8 for PDF/A-1a, -1b, -2a, -2b, -2u,
   --  -3a, -3b and -3u.
   --  @field Picture_Resolution The pixels per inch pictures are scaled down to in smaller copies.
   --  @field Picture_Quality The JPEG quality of pictures written as JPEG in smaller copies.
   --  @field Pen_Color The palette slot of new drawings.
   --  @field Pen_Width The line width of new drawings, in points.
   --  @field Signature_Picture The picture "Sign with picture" places, as a path of at most Longest_Signature
   --  bytes of UTF-8; empty until one is chosen. Only the path is kept, never the picture.
   --  @field Signature_Opacity How opaque a newly placed signature picture is, in percent.
   --  @field Source_Editor Program and arguments that open a source line, split at spaces; %f stands for the
   --  file and %l for the line. Empty shows the line in the status bar instead.
   --  @field Bindings Digit and Alt letter shortcuts.
   --  @field Recovered Backup was used.
   --  @field Recent At most twenty paths.
   --  @field Restore_Session Reopen the last session's windows and tabs when started without files.
   --  @field Session Windows and tabs open when the viewer last quit.
   --  @field Writable Compatible preferences.
   type Config is record
      Width : Positive range 320 .. 16384 := 1024;
      Height : Positive range 240 .. 16384 := 768;
      Theme : Guikit.Draw.Theme_Kind := Guikit.Draw.Theme_Dark;
      Mode : Natural range 0 .. 3 := 0;
      Locale : Language := Automatic;
      Separate_Cover : Boolean := True;
      Auto_Reload : Boolean := True;
      Dark_Pages : Boolean := False;
      System_Trust : Boolean := True;
      Auto_Revocation : Boolean := False;
      Advance_Seconds : Positive range 1 .. 3600 := 10;
      Image_DPI : Positive range 36 .. 1200 := 150;
      Archival_Level : Positive range 1 .. 8 := 4;
      Picture_Resolution : Positive range 36 .. 2_400 := 150;
      Picture_Quality : Positive range 1 .. 100 := 75;
      Pen_Color : Natural range 0 .. 5 := 4;
      Pen_Width : Positive range 1 .. 12 := 2;
      Signature_Picture : Ada.Strings.Unbounded.Unbounded_String;
      Signature_Opacity : Positive range 5 .. 100 := 100;
      Source_Editor : Ada.Strings.Unbounded.Unbounded_String;
      Bindings : Shortcuts := [others => Unassigned];
      Recovered : Boolean := False;
      Recent : Paths.Vector;
      Restore_Session : Boolean := True;
      Session : Window_Lists.Vector;
      Writable : Boolean := True;
   end record;
   --  Insert or move a recent path to the top.
   --  @param Value Preferences.
   --  @param Path User-opened file.
   procedure Remember (Value : in out Config; Path : String);
   --  Insert or move a recent path to the top, and say whether that changed the list.
   --  @param Value Preferences.
   --  @param Path User-opened file.
   --  @param Changed False when Path already headed the list or was not accepted.
   procedure Remember (Value : in out Config; Path : String; Changed : out Boolean);
   --  Read compatible preferences or recover their backup.
   --  @param Store Viewer directory.
   --  @param Value Decoded preferences.
   --  @return Whether valid defaults or known settings were obtained.
   function Load (Store : Viewer_Files.Owner; Value : out Config) return Boolean;
   --  Save a validated configuration.
   --  @param Store Locked viewer directory.
   --  @param Value Preferences.
   --  @return Whether settings were durably saved.
   function Save (Store : Viewer_Files.Owner; Value : Config) return Boolean;
end Viewer_Settings;
