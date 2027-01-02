# Changes

## Unreleased

* "Save copy with text field as", "Save copy with check box as", "Save copy with radio buttons as", "Save copy
  with drop-down list as" and "Save copy with signature field as" (pdflib D94) add a named, fillable field over
  an area clicked at two corners, so a document becomes a form. The document's own form fields can be removed
  from copies or moved in Details, like its annotations.

* S in the marks list sorts it by page, by date with the newest first, or by kind, replies staying under their
  note.

* "Change note icon" (pdflib D93) moves the chosen note's icon through the seven standard icons, kept in copies
  and comment files; "Filter comments" lists in Details and Annotations only the comments whose kind, author,
  status or text holds the words given, and the marks list's find also matches kinds, statuses and icons;
  "Sort comments" orders them by page order, author, date, kind or status.

* "Set review status" (pdflib D91) moves the chosen note's or comment's status through Accepted, Rejected,
  Cancelled and Completed, kept as a reply that copies and comment files carry; "Save comment summary as" and
  "Save pages with comment summary as" (pdflib D92) write the comments page by page as a new PDF, alone or after
  each page; the settings panel chooses the resolution and quality of pictures in smaller copies.

* "Reply to comment" (pdflib D89) answers a local note or one of the document's comments with a reply that is
  listed in its thread and written into copies as a reply; "Type signature" and "Draw signature" make the
  signature picture from a typed name or from strokes drawn on the page.

* "Sign with picture" (pdflib D88) puts the signature picture where the page is clicked, as a mark that is
  dragged and resized like a drawing and saved with the other marks; "Choose signature picture" and the settings
  panel pick the picture, of which only the path is kept, and its opacity.

* "Change link target" (pdflib D87) sends a link already in the document to another page or web address in
  copies, and "Remove annotation from copies" now also leaves a link out.

* "Save copy without attached file as" (pdflib D86) leaves out the attached file chosen in Details, and "Save
  copy with link as" takes an area clicked at two corners when no text is selected.
* "Save copy with attached file as", "Save copy with page labels as" and "Save copy with link as" (pdflib D85):
  a file attached with a description, page labels typed as ranges such as `1 i, 5 1`, or removed, and a link over
  the selected text to a page or a web address.
* "New PDF from pictures" (pdflib D84): a page for each picture of a folder, or for one picture, on pages of the
  picture's shape, A4 or Letter, opened when made.
* "Save copy with properties as" (pdflib D83): the title, author, subject and keywords, each shown as it is and
  written when changed.
* "Save accessible copy as" (pdflib D82): the language, the title, shown instead of the file name, and
  alternative text for each tagged picture and formula without one, asked for in turn with each picture's page
  shown, written as an update after the document's bytes with the marks and filled-in fields.
* A placed picture is faded with Alt and Page Up or Page Down, moved with Alt and the arrows and resized with Alt,
  Shift and the arrows while it is shown; the field names its opacity and size, and the preview fades with it.
* "Batch copies" also makes copies with passwords, asked for once and wiped when the batch ends, and copies with a
  watermark across every page.
* PDF/A-1a (pdflib D81): the level A rules with every PDF/A-1b one, the copy in PDF 1.4.
* "Check accessibility" (pdflib D79): the document checked against the rules of PDF/UA-1 that can be judged from
  the file, on a background task; the message names each problem with its first page.
* PDF/A-2a and PDF/A-3a (pdflib D80): two more levels in the settings, which now list all eight in order; an
  untagged document, content outside the tags, tags of unknown types or no document language is refused.
* "Batch copies": PDF/A, smaller, fast web view or flattened copies of every PDF in a folder and the folders
  inside it, written under the same paths below another folder on a background task; protected and damaged files
  passed over, no file replaced, and the copies written, refused and passed over counted.
* PDF/A-2u and PDF/A-3u (pdflib D78): two more levels in the settings; text that maps to no Unicode is refused,
  and fonts whose text comes from their program get a Unicode map in the copy.
* "Search folder": the PDFs of a folder and the folders inside it searched for a text on a background task, case and
  line breaks ignored, protected and damaged files counted as not searchable; the places found are listed with
  their file, page and text, and Enter opens the file at that page.
* PDF/A levels (pdflib D77): the settings choose PDF/A-1b, -2b or -3b under Export, and "Check PDF/A" and "Save
  PDF/A copy as" follow it, the message naming the level. PDF/A-1b copies are PDF 1.4 with the standard fonts as
  CFF programs and refuse transparency, JPEG 2000 and layers; PDF/A-3b copies keep attached files.
* "Check PDF/A" and "Save PDF/A copy as" (pdflib D76): the check names what keeps the document from PDF/A-2b, each
  problem with its first page, and whether a copy can fix it; the copy, written off the window's thread with the
  marks and filled-in fields first, gets XMP metadata, an sRGB output profile, the standard fonts embedded and the
  other fixes, and is refused, naming why, when a problem cannot be fixed.
* "Compare with another version" compares the drawing too: pages of the same number are drawn at 48 dots per inch
  and the parts that differ, other than word changes, are listed as Drawing changes and marked in amber.
* "Save fast web view copy as" (pdflib D74, D75): a linearized copy, the first page and what it uses first, with
  the hint tables, the marks and filled-in fields written in first; a protected document's copy stays protected
  with its password.
* CI: the printing check leaves out what only lpstat and a host without GDI printing can check on Windows, the
  media check waits for the output to play before pausing, and a failing macOS suite runs again under lldb.
* Pictures on every page and a preview: Shift on the second corner puts the picture in the same box on every page,
  and while the new PDF's path is asked for the picture is shown in its box, decoded off the window's thread
  (Viewer_Picture_Preview); a file that is no picture is reported then.
* "Save a copy with a picture as" (pdflib D73): two clicks draw a box on the page, then a PNG, JPEG or other picture
  goes into it, fitted with its proportions kept and its transparency kept, in a new PDF.
* The media player gives where it stopped before it says it has paused or ended, so a pause read at once is where
  the sound stopped.
* CI prints macOS's crash report when the suite aborts there.
* Guikit draws joining scripts through the shaping crate, which the three manifests now pin.
* Spreadsheets: "Save the text as" with a path ending in .csv or .xlsx writes the tables' cells as cells, each other
  line a row of one cell; CSV puts an empty row between pages, and Excel a sheet for each page.
* Printing, page images and the text exports follow the layers switched in Details. A printed PDF is a copy that
  starts with them (pdflib D72), without marks when marks are left out.
* Layers (pdflib D69): Details lists a document's layers, indented as it groups them, and Enter or a click switches
  one on or off; the page, thumbnails, text and reflow view follow. Groups of which one may be on and locked layers
  keep their rules.
* "Save flattened copy as" (pdflib D70) writes a copy whose comments, marks and filled-in fields are drawn into its
  pages and can no longer be changed; links stay and the form is left out.
* Reflow view: Ctrl+Alt+R shows the page's text wrapped to the window in one column, headings in colour, tables
  a row to a line, two columns read left first; arrows and the wheel scroll it and Esc shows the page again.
* The web page, rich text and Word exports keep each run's font, size, weight, slant and colour (pdflib D68),
  write two-column pages in two columns, turn lined-up cells into tables, and put the page's pictures where they
  stand as PNG.
* "Save the text as" writes a web page (.html), rich text (.rtf) or a Word document (.docx) as the path's ending
  says, with the paragraphs and headings recovered from the page's lines; .txt is plain text as before.
* Page images, printing and the other exports draw text in Helvetica, Times and the other base fonts a document
  does not embed. They opened documents without the bundled standard fonts, so that text was left out; the
  window always had them.
* Comments and form values in other alphabets (pdflib D65): text boxes, stamps and filled-in fields written into
  a copy are shaped and drawn in an embedded font when their text is not Latin, as headers and footers are.
* Page images as PNG, JPEG or TIFF, by the path's ending, at 72, 150, 300 or 600 DPI as the new Export setting
  chooses. "Save this page as an image" and "Save every page as images" replace the PNG-only commands.
* Headers, footers and watermarks in other alphabets (pdflib D64): Arabic, Urdu, Hebrew, Greek and other text is
  shaped, set right to left where it should be and drawn in an embedded TrueType font, the bundled DejaVu Sans or,
  when it lacks a letter, a system font that has them all. Arabic, Hebrew, Farsi, Urdu and Yiddish offer footers
  and watermarks in their own words.
* Whole documents exported: "Save every page as PNG images" writes each page to a file of its own (book-1.png,
  book-2.png, ...), checking every name before it writes; "Save the text as" writes every page's text to one
  UTF-8 file, a form feed between pages.
* "Export comments as" includes the document's own comments, as the tab changed them (pdflib D63), so it is
  offered for any document.
* Copies with text on every page (pdflib D61): "Save a copy with a footer as", "with a header as", "with a
  watermark as" and "with Bates numbers as" ask for the text, or the first Bates number, then the new PDF's path.
  {page}, {pages} and {bates} become each page's number, the page count and its Bates number.
* Comments travel to and from other PDF readers (pdflib D62): "Export comments as" writes the marks to an XFDF or
  FDF file, and "Import comments from" adds such a file's annotations as marks, as one step to undo, saying how
  many were left out.
* Encrypted documents can be arranged, merged, split, redacted, made smaller, signed and saved as page images
  (pdflib D60). Each asks for the document's password and checks its permissions, and a new PDF written from one
  keeps its protection: the same opening password and permissions, AES-256, and an owner password nobody knows.
  Rewriting the pages of an encrypted file in place is still refused.
* "Save a copy with a password as" protects a copy with an opening password and, optionally, a permissions
  password that leaves printing, forms and notes allowed; "Save a copy without a password as" writes an
  encrypted document's pages unprotected. Both need the owner password of an encrypted document.
* The interface's text is set in the font Files uses: the host's preferred monospaced font, found as Files finds
  its own (Noto Sans Mono or DejaVu Sans Mono on Linux), else the bundled DejaVu Sans Mono. guikit lays text out
  in fixed cells, so the proportional DejaVu Sans showed letters unevenly spaced.
* The command palette shows a line under each command saying what it does, in every language, as Files' palette
  does; its rows have Files' height and the window behind it is no longer dimmed. Screen readers hear the
  description with the command.
* The settings open in a window of their own, as Files' do: 760 by 680, filled by the settings pane. Ctrl+Comma
  brings an open settings window to the front; Escape, its close button or closing it ends it, and it closes
  with the last window that shows documents. A change shows at once in every window.
* The print dialog, as Files draws its own: a titled panel over the window with Files' accent band and close
  button, the document's name, a row per setting with its label and guikit's stepper (the page list a field),
  the current row ringed, and Print and Cancel buttons; the sheet preview sits at its right. A click on a step
  button changes its row, a click on a row chooses it, and Print, Cancel and the close button do what Enter and
  Esc do. Screen readers hear each row's label with its value, and the step buttons as buttons.
* The desktop opens its window again. Since separate windows came in, the window was allocated at a level
  guikit's drop watch could not keep, so the viewer stopped at start with an accessibility check failure; the
  tests open no real window and did not see it.
* The search form, as Files' filter field: Ctrl+F shows guikit's search field with the caret and selection, and
  after it a chip per option (literal, whole words, hidden text) in Files' scope chip look, lit while the option is
  on. A click on a chip turns its option on or off, as F2, F3 and F4 still do, and the keys are listed under the
  field. Screen readers hear the chips as buttons, pressed while on. It spans the document once in split view.
* The information pane, as Files shows its own: Ctrl+I, the toolbar's information button or a new Info toggle at
  the right end of the bottom bar opens it at the window's end beside the page, which narrows to make room. It
  draws Files' band along its top and line along its edge, the document's name as a bold heading, then Files'
  Filesize, Permissions and Details sections with their labels in bold over their values, guikit's close button,
  and a scrollbar the wheel moves. It replaces the information view that hid the page, and stays open across
  tabs; Esc closes it. Screen readers hear it as a pane of its lines.
* The file chooser is a dialog over the document, as Files lists a folder in its Details view: Back, Forward and
  Up with Files' glyphs beside the path bar, Name, Modified and Size headings that sort the list and mark its
  direction, each entry's time and size, and a name field beside Cancel and Open. Typing chooses the first entry
  the name begins; a typed path opens from the folder shown. Its icons come from guikit's own file icons and
  glyphs, drawn over the backdrop.
* File chooser, as Files lists a folder: a path bar of breadcrumbs with chevrons, each a button for its folder and
  the first ones giving way to an ellipsis when they do not fit, above rows drawn with guikit's item grid: Files'
  folder, PDF and parent icons in their colours, the chosen row selected, the one pointed at lit, every other one
  shaded, and a scrollbar when not all fit. An empty folder says so. Screen readers hear the breadcrumbs as
  buttons that open their folders.
* Command palette, as Files has it: guikit's palette, centred near the top over the dimmed window, with a search
  field, the keys of each command beside it, a close button and a scrollbar. Typing finds commands by name or by
  their keys; a click outside closes it. Screen readers still hear each command as a menu item that runs it.
* Settings panel, as Files shows its settings: a pane centred across the window below the toolbar, where
  guikit lays out Files', over guikit's backdrop dimming the whole window, toolbar and bars too. Nothing under
  the backdrop shows a tooltip.
* Sidebar, as Files draws its folder tree with guikit's menu tree: a bordered panel with a shadow and a title
  band naming the section, guikit's close button at the band's end, which hides the sidebar, rows in Files'
  shades for chosen, pressed and hovered, indented by level in the outline, and guikit's scrollbar while the
  rows or thumbnails go on past the panel. The title no longer carries "F4".
* Bottom bar, closer to Files': a layout switcher at its left, guikit's segmented control with a picture of each
  page layout as Files' view switcher has its views; Files' zoom slider, with marks parting its track, before the
  zoom at the bar's right end, which keeps its width while the zoom changes; dividers the bar's full height; and
  tooltips over the switcher, the slider and the fields.
* Tab bar, as in Files: the tabs run along the window's top, above the toolbar. The shown tab takes the
  toolbar's colour and opens onto it; the others have a shade between it and the bar's, a hovered one nearer
  its own, with a line ending each tab. The shown or a hovered tab has guikit's close button, the button after
  the tabs opens another document, and resting on a tab shows its whole path.
* Blank pages: "Insert a blank page after this page" puts a blank page the size of the page before it into new
  PDFs and page changes saved into the PDF, and "b" in a page list does the same where it stands (pdflib D59);
  thumbnails show how many follow a page, and "Remove blank pages after this page" takes them away.
* Split into several PDFs: a page list whose parts "/" separates, proposed as two halves, is written as one new
  PDF per part, numbered after the name chosen, such as book-1.pdf and book-2.pdf; nothing is written while one
  of them exists until replacing is agreed.
* Save page changes into this PDF, from the commands or a new Save button in the toolbar: the open file is
  rewritten with its pages in the order the thumbnails were dragged into, turned and cropped, with the edited
  outline and without the pages left out. It asks every time, warns on signed documents, keeps the file's
  permissions and no backup. The tab's marks and annotation changes follow their pages, turned or cropped with
  them; those on pages left out are removed, and the question says how many.
* Repaired documents: redacted copies, smaller copies and new PDFs of pages are written for documents that opened
  only with repair, and open without it (pdflib D58); a PDF appended to one is repaired too.
* Page overview: Ctrl+E, a toolbar button or "Page overview" shows a grid of every page's thumbnail in place of
  the page; arrows choose, Enter or a click shows the page, Esc closes. Screen readers hear it as a list of pages.
* Sidebar thumbnails: the wheel scrolls them without changing the page; after a click, F4 or "Page thumbnails",
  Up, Down, Page Up, Page Down, Home and End move through them; they grow with the sidebar's width.
* Bottom bar, as in Files: the status text, then fields for the page, the document's size in kilobytes and in
  pages, and the zoom as a percentage, with dividers between them, and Files' zoom slider (a thin track filled up
  to the zoom, and a knob), on which a press or a drag sets the zoom on a logarithmic scale from 10% to 800%.
* Settings panel, as in Files: Ctrl+Comma, or "Settings" in the commands, shows every setting in four sections
  (Appearance, Reading, Drawing, Signatures) with guikit's settings panel, the one Files' settings pane uses. Seconds
  per page, the source editor and reopening the last session no longer need the settings file edited by hand. A
  change is in force and saved at once; "Reset settings" puts them back to their defaults.
* Keys as in Files: F6 moves between the panes of a split view ("Switch pane" in the commands), as it does in
  Files, and focus mode moves to Shift+F6.
* Toolbar: drawn as Files draws its toolbar. Icon buttons in six groups with thin dividers replace the text and
  letter buttons; a button shows a box only while hovered or pressed, or while its setting is on (the sidebar,
  repair mode), which screen readers now hear as pressed. Half a second's rest on a button shows its name. The
  zoom is a field. The icons are shape files in `share/toolbar`, in Files' icon format, read through guikit.
* Languages: the interface now speaks the sixteen languages Files translates in full, adding Dutch, Italian,
  Portuguese, Finnish, Arabic, Hebrew, Persian, Urdu and Yiddish. Arabic, formerly a right-to-left layout with
  English text, has its own texts. The windows load the system's fallback faces after DejaVu Sans, so letters it
  lacks (Urdu's heh goal, yeh barree and full stop) are drawn. The new texts await checking by native speakers.
* Signing: "Sign a copy as" writes a new PDF with the tab's marks, signed with the key of a PKCS#12 file as an
  invisible signature over the whole copy (pdflib D57). The key file's password is asked for each time, used once
  and never kept. The source is never changed.
* Smaller copies: "Save smaller copy as" writes a new PDF without what the document does not use, its data
  compressed again and pictures shown finer than 150 pixels per inch scaled down (pdflib D56); "Save smaller copy,
  keeping pictures, as" keeps every pixel. The source is never changed.
* Redaction: "Mark areas to redact" marks areas of a page with two clicks, drawn in red, and "Save redacted copy
  as" writes a new PDF from which what lies under them is removed, not only covered, each area painted black
  (pdflib D55). The source is never changed, and the areas are kept in the tab only.
* Sound and picture in step: media now play through videolib's and audiolib's own players (Videolib.Players,
  Audiolib.Playback), which send the sound to the system's sound output and time the video by the frames
  actually heard, so a pause stops both and nothing drifts. The sound programs remain as a fallback where there
  is no sound output.
* Sound and video: media embedded in a document are listed in Details and played on request through videolib
  and audiolib, drawn in their place on the page, with sound through the platform's sound program (Hostkit
  PlaySound on Windows, only compile-checked). Lists come from pdflib D54.
* Compare with another version: the open document's words are diffed with another PDF's on the writer task,
  and the sidebar's Changes section lists what was added, removed or changed, tinted on the pages.
* Print layout: paper size, orientation, actual size or fit, 2 to 16 pages per sheet and booklets, with a
  preview of each sheet side in the Print dialog. CUPS gets lp options; booklets, and every layout on Windows,
  are put together by the viewer as sheet pictures. PNGs are encoded in a task with a large stack, because
  zlib's Deflate copies its input onto the stack.
* Printing: Ctrl+P opens a Print dialog for the printer, pages, copies, two-sided printing and marks. Linux
  and macOS hand the PDF to CUPS's lp (encrypted documents as page pictures); Windows prints pages as pictures
  through Hostkit's GDI printing, which has only been compile-checked. Documents that forbid printing are
  refused.
* "Save marks into this PDF" writes the marks, fields and annotation changes into the open file, after confirmation.
* Pages can be reordered, left out or merged with another PDF's pages into a new PDF.
* Pages can be turned, and another PDF's chosen pages inserted anywhere, in a new PDF; dragging thumbnails
  proposes a new order. New PDFs keep page labels, outline entries and named destinations.
* Pages can be cropped, and outline entries added, renamed and removed, for new PDFs of pages.
* Pages can be left out of new PDFs from the thumbnails, and crops are kept with the document's state.
* Pages can be turned for new PDFs from a command, shown on their thumbnails, and outline entries pointed at
  the current page. Merged pages keep the other PDF's crops, and crops survive saving marks into the PDF.
* Undo and redo cover changes to the document's own annotations. Drawings resize from their sides as well as
  their corners. The magnifier stays sharp above 400% zoom by doubling the pixel density instead.
* Translated default stamps are saved as PDF's standard Approved stamp (pdflib D50).
* SyncTeX forward search uses the input file that names the wanted file most closely.
* Ink is drawn as a smooth curve through the midpoints between its points, on screen and in annotated copies.
* Windows reads pages aloud through its speech service and copies regions as images to its clipboard, both
  through Hostkit; saving marks into an open PDF no longer fails there because the viewer holds the file.
  None of this has run on Windows yet.
* Encrypted documents can have form fields filled and their annotations changed; these are held in the tab
  and written when you save, never stored in the private state.
* Documents whose page tree repair rebuilt can be copied with marks and saved into; the copy gets a new page
  tree (pdflib D53).
* "Check revocation online whenever signatures are checked" (setting auto_revocation, off by default).
* Annotated copies and "Save marks into this PDF" work for encrypted documents, encrypting what they add with
  the document's own key and asking for its password when it has one, used once and never kept, and for
  repaired documents, whose copies open without repair (pdflib D52).
* Signatures are also checked against the certificate authorities this computer trusts, and "Check revocation
  online" fetches the signers' CRLs and OCSP responses for the current document (pdflib D51). The viewer
  contacts the network only through that command.
* The document's own annotations can be moved, resized and given the pen colour in the annotated copy.
* Tabs can be reordered by dragging them along the tab bar, or with Ctrl+Shift+Page Up and Page Down.
* Started without files, the viewer reopens the windows and tabs open when it last quit.
* Fixed a window that could stop redrawing after a state save finished while another window was in front.
* Added separate windows: Ctrl+Shift+N opens one, Ctrl+Shift+W closes one, and a tab dragged off the tab bar
  moves into a window of its own or into the window it is let go over.
* Added changing the document's own annotations in the annotated copy: new text, removal and restoring, kept with the marks.
* Added polygons, drawn corner by corner, and stamps with their own text, saved as polygon and stamp annotations.
* Ctrl+F in the marks list finds marks by their note, label or quote.
* Added a highlighter pen: a wide stroke the text shows through, saved as a see-through ink annotation.
* Added a tool to move and resize drawings by dragging them or their corners; Delete removes the held one.
* Drawing works on every page in view in continuous layouts, not only the current page.
* Text box text wraps inside its box, and a new text box takes the pen's colour and width.
* Added undo and redo for changes to the marks on Ctrl+U and Ctrl+Y.
* The pen colour and width for drawings are remembered with the preferences.
* Added drawing on pages: freehand ink, rectangles, ellipses, text boxes, lines and arrows, saved into the
  annotated PDF copy, with a pen colour and width for new drawings.
* Added red and black to the mark colours.
* A click on an attachment's pin icon on the page offers to save that file.
* Added a list of trusted certificates, where one can be removed.
* Added trusted certificates for signature checks: a signer leading to one reads "Signature valid".
* A signer that does not lead to a trusted certificate now reads "not verified" rather than "not valid".
* Added listing a document's attachments in Details and saving one to a chosen file.
* The magnifying lens renders the page at twice the zoom instead of enlarging the screen image.
* Entered form values are kept with the document's local state and come back on reopening.
* Added checking digital signatures; Details lists each one.
* Added filling in form fields; the values go into the saved PDF copy.
* Added saving the current page as a PNG image and saving an unchanged copy of the PDF.
* Added copying a page region as an image on Ctrl+K.
* Added a split view on F10.
* Added saving a copy of the PDF with the marks as PDF annotations.
* Added French, Spanish, Swedish and Norwegian (Bokmål) interface text.
* Added reading pages aloud on F12 with the system's speech program.
* Added SyncTeX search between pages and TeX sources: Ctrl+click on a page and --forward LINE:FILE.
* Added a magnifying lens on F2.
* Added a distance measuring tool on Ctrl+M.
* Added a presentation mode on F5 with optional automatic page turning.

* Added continuous facing pages, which scroll spreads as rows.

* Added Dark pages, which inverts page and thumbnail lightness while keeping hue.

* Reopen a document automatically at the same page when its file changes on
  disk, after a short wait and with retries while a writer finishes. Toggle it
  with Reload changed files.

* Fixed a failed thumbnail or details request hiding the whole document, tile jobs
  escaping the worker memory budget, Shift+Right at the end of a page clearing the
  selection, a crash on ../ at a drive root, the window growing on HiDPI restarts
  and repeated settings writes when no state slot is free.

* Render saved mark colors and allow changing them with C in the mark list.
* Defer file drops and native open events during dialogs. Preserve interrupted
  edits while resolving a background save error.

* Added zoom entry and presets, separate cover control, filtered sidebar lists,
  individual recent removal, Alt shortcuts and editable text selections.
* Added confirmed web dispatch for macOS and Windows, earlier Finder registration
  and an installed desktop verification command.

* Added the empty English and German desktop, headless checks and a live Vulkan readback test.
* Added checked file input and regression tests for mutation, replacement and reopening.
* Added public PDF rendering and text probes, native dependency checks and integration
  bundles for pdflib and Guikit.
* Added staged authentication, bounded workers, strict structural checks,
  repair diagnostics, indexed geometry and rendering caches.
* Added the PDF reader window with tabs, drag and drop, a background file
  picker, masked password entry, zoom, rotation and three reading modes.
* Added page labels, navigation history, thumbnails, read-only properties,
  outline and link navigation, and a confirmation dialog for web addresses.
* Added cancellable Unicode search, reading-order selection, oriented
  highlights and permission-checked clipboard copy.
* Added private reading state, bookmarks, notes, highlights, recent files,
  conflict detection, backup recovery and explicit JSON and Markdown export.
* Added Danish, mirrored controls, high contrast, shortcut editing and
  accessible document, link, menu, tab and selection nodes.
* Added page and text corpus checks, strict and repair regressions, stress
  testing, gcov measurement and a SPARK audit of reservation arithmetic.
* Added Linux prefix packaging, platform installer tooling and a release
  report that fails when required evidence is absent.
* Kept the active tab visible on overflow and isolated failed saves so
  discarding one document cannot discard another document's changes.
