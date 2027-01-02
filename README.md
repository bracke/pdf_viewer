# PDF Viewer

Native Ada 2022 desktop application in development. Open local PDFs with the toolbar,
Ctrl+O, drag and drop, or file arguments. The reader speaks the sixteen languages Files
translates in full: English, German, Danish, French, Spanish, Swedish, Norwegian (Bokmål),
Dutch, Italian, Portuguese, Finnish, Arabic, Hebrew, Persian, Urdu and Yiddish.
Ctrl+O opens a dialog over the document that lists a folder as Files' Details view does. Back, Forward and Up
(Alt and the arrows) sit beside a path bar of breadcrumbs, where a click goes to that folder. The Name, Modified
and Size headings sort the list, folders first; a second click reverses it. Each subfolder and PDF has a row with
Files' icon, its time and its size. Click a row, or choose it with the arrows and press Enter or Open, to open it.
Typing goes into the name field and chooses the first entry it begins; a typed path is opened from the folder
shown. Cancel, Escape or a click outside the dialog closes it.
Use F1 for commands: as in Files, a command palette opens over the window. Type to find a command by its name
or its keys, move with the arrows, and press Enter or click to run it; each command shows a line saying what it
does below its name, and its keys beside it.
Escape, the close button or a click outside closes the palette. This build has no platform release qualification.

The toolbar looks like Files': icon buttons in groups (open and commands; history and pages; zoom and fit;
turning and layout; find, details and sidebar; focus, full screen, repair mode and closing the tab), each
showing a box only while the pointer is over it, while it is pressed, or while what it switches is on. Resting
the pointer on a button for half a second shows its name. The icons are in `share/toolbar`.

The bottom bar looks like Files' too. On its left a switcher, like Files' view switcher, shows the four page
layouts as pictures, the shown one chosen; a click chooses another. Then come the status text, fields for the
page (a click goes to a page) and the document's size in kilobytes and in pages, Files' zoom slider from 10% to
800%, on which a press or a drag sets the zoom, and at the right end the zoom as a percentage (a click edits
it). Resting on the switcher, the slider or a field shows what it does.

## Build and check on Linux

Use Alire with the sibling projects listed in [the dependency record](docs/DEPENDENCIES.md).
Apply the [required pdflib and Guikit changes](upstream/README.md) before building.
The original sibling revisions lack APIs used by the viewer and its tests.
Keep their original directory names. The manifests select GNAT Native 15.2.1 and development
profiles. Install the Vulkan loader, GLFW and an available display backend for a live run.
The Linux link audit uses binutils. The probe reads the sibling pdflib fixture tree and
`/usr/share/color/icc/colord/sRGB.icc`. Set `PDF_VIEWER_TEST_ICC` to a trusted RGB ICC
profile to use a different local fixture.

```
alr -n update
alr -n --chdir=tests update
alr -n --chdir=tools update
alr -n build
alr -n test
alr -n --chdir=tools build
tools/bin/check_all
bin/pdf_viewer --headless-gui
bin/pdf_viewer
```

Run tools from the application root. The development check prints capability gaps as BLOCK
and unavailable live checks as SKIP. Neither qualifies a platform. See [task status](docs/TASK_STATUS.md)
for measured results and [the implementation plan](pdf_viewer_implementation_plan.md) for phase gates.

## Licensing

[Application license](LICENSE) applies to viewer code. DejaVu Sans and DejaVu Sans Mono are distributed with
[their notice](share/fonts/DejaVu-NOTICE). URW Base 35 is separate font data distributed under
AGPL-3.0 with a font exception and [its own notice](share/fonts/urw-base35/COPYRIGHT.debian).
See [fixture provenance](tests/fixtures/MANIFEST.md).

## Vulkan image test

Run `tools/bin/probe_vulkan` to test a real Vulkan swapchain on drivers with
`VK_EXT_headless_surface`. It presents five frames and checks the returned
pixels and transfer counts. Exit 77 means the extension is unavailable.
The desktop window and input path have their own `bin/pdf_viewer --live-smoke`
test. The development check runs both and reports their statuses independently.

## Structural checks

`bin/pdf_viewer --check file.pdf [more.pdf ...]` requires strict structural
opening. `--check-repair` permits bounded repair and reports reconstructed
structure. Neither mode writes the source or validates rendering. Both try
the empty password only. Any unsuccessful input makes the command exit 1.
For names beginning with a dash, use a relative path starting with `./`.

## Reading

Run `bin/pdf_viewer tests/fixtures/basic.pdf` to open a sample. Additional paths
open in separate tabs, along the window's top as in Files: the shown tab
opens onto the toolbar under it, and the shown or a hovered tab has a close
button. The button after the tabs opens another document, and resting on a
tab shows its whole path. Use Ctrl+Tab to cycle them and Ctrl+W to close a tab.
Page Up and Page Down navigate. Ctrl+plus and Ctrl+minus zoom, Ctrl+0 fits
the page, Ctrl+R rotates, and M cycles single, spread, continuous and
continuous facing modes.
Ctrl+Shift+0 sets 100% (96 logical pixels per inch). Click the percentage
or press Ctrl+Z to enter 10 through 800. Up and Down step through presets.
Ctrl+L toggles a separate first page in spreads. Drag to pan. B toggles the sidebar.
Shift+F6 toggles focus mode, F6 moves between the panes of a split view (as in Files), and F11
toggles fullscreen. Ctrl+Comma opens the settings in a window of their own, as in Files: theme, language,
layout, dark pages and the separate first page; reloading, reopening the last session, seconds per page in
presentations and the source editor; the pen's colour and width; and the two signature options. Up and Down move
between settings, Left, Right and Space change one, Ctrl+Tab moves between the four sections, and
Escape, the close button or closing the window closes it. As in Files, Ctrl+Comma brings an open settings window
to the front, and it closes with the last window that shows documents. A change is in force in every window and
saved at once. "Reset settings" in the commands
puts them all back to their defaults. Esc dismisses the active prompt, exits a focused or fullscreen
view, or quits. Use Ctrl+Q to quit immediately.

A tab whose file changes on disk reopens at the same page after a short
wait. Reload changed files in the command list turns this off. Dark pages
inverts page lightness for night reading while keeping colours apart.

F5 starts a presentation: one fitted page at a time, full screen and
without controls. Click, Space, Right or Page Down turn the page, Left or
Page Up go back, and A turns pages every few seconds (10 by default; set in the settings panel).
Esc or F5 ends it and restores the previous layout.

Ctrl+M measures: click two points on a page and the status bar shows the
distance in millimetres, inches and points. Esc stops measuring.

F2 shows a magnifying lens that follows the pointer over the page. It
shows the page at twice its size, rendered sharply in the background a
moment after it moves (above 400 % zoom it stays an enlarged view).

F10 splits the view: two tabs side by side, or, with one tab open, the
same document twice, so two places can be read at once. A click in a pane
makes it the one that keys act on; F10 again returns to one pane.

Ctrl+Shift+N opens another window, up to four, and Ctrl+Shift+W closes one;
closing the last window quits. Each window has its own tabs. Drag a tab
well away from the tab bar to give it a window of its own, or let go of it
over another window to move it there; "Move tab to new window" in the
command menu does the same from the keyboard. Opening a file that is
already open, in any window, shows its tab and brings that window forward.
Files opened by the system or dropped go to the window that has the
keyboard. Marks, saved positions and preferences are shared by all windows.
Drag a tab along the tab bar to change its place, or move the current tab
with Ctrl+Shift+Page Up and Ctrl+Shift+Page Down.

Started without files, the viewer reopens the windows and tabs that were
open when it last quit, skipping files that no longer exist. The window that
had the keyboard comes back first. Turn off "Reopen the last session at start" in
the settings panel to start empty instead.

"Save a copy with marks as PDF annotations" (command menu, or a bound key)
writes a new PDF holding the original bytes unchanged followed by one
incremental update: each highlight becomes a highlight annotation on every
page it covers and each note a note annotation, so other PDF readers show
them. The source is never written. Documents that forbid copying text are
refused. In an encrypted document the added annotations are encrypted with
the document's own key; if it opens with a password, the viewer asks for it
when you save, uses it for that save only and keeps it nowhere. A repaired
document's copy gets a complete cross-reference table, so other readers open
it without repair. When repair had to rebuild the page tree from loose
pages, the copy gets a new page tree too.

Annotations that are already in the document can be changed in that copy
too. Choose one in the Details or annotations list (F4), then run "Change
annotation text", "Remove annotation from copies" or "Restore annotation"
from the command menu. The list shows "Changed:" or "Removed:" before it,
and a removed annotation is crossed out in red on the page. The changes are
kept with the document's marks, so they come back when it is opened again,
and only the annotated copy carries them: the viewer still shows the
document as it is. Form fields, pop-ups and annotations the document locks
cannot be changed.

With "Adjust drawings" on, the document's own annotations on the current
page can be dragged to move them or by a corner to resize them in the copy.
The page still draws them where they were, so the old place is crossed out
and the new one outlined. "Give annotation the pen colour" recolours the
chosen annotation in the copy: notes, lines, shapes, ink and text markup,
which other readers then draw again in the new colour.

"Save pages as a new PDF" proposes every page, such as "1-12"; type the
pages in the order wanted, such as "3, 1-2, 12-10", to reorder them, and
leave pages out to delete them from the new file. "4-" runs to the last
page, and "@90", "@180" or "@270" after an entry turns its pages clockwise,
as in "1-2@90", and "b" puts in a blank page the size of the page before
it, as in "1, b, 2-". Dragging a thumbnail in the sidebar onto another place moves
that page there, and the command then proposes the new order. "Append
another PDF and save as a new PDF" asks for a second PDF, then proposes
"1-12, 2:1-": "2:" marks the second PDF's pages, so "1-3, 2:1-2, 4-"
inserts its first two pages after page 3. Both then ask for the new file's
path, which may be neither source; the sources are never written. Each page
keeps its page label, the outline keeps the entries whose pages are kept,
and links to pages that are left out go nowhere.

"Crop pages for new PDFs" takes two clicks on the page, at opposite corners
of the area to keep; with Shift held on the second click every page gets
the same box. The box shows as a frame, and "Remove crops" forgets them all.
In the sidebar's outline, "Add outline entry for this page", "Rename outline
entry" and "Remove outline entry" edit the outline; removing an entry also
removes those below it. Outline edits stay in the tab; crops are kept with
the document's private state, like marks, and come back when it is opened
again. Both are used by the next new PDF of pages, whose outline is then the
edited one; the open document is not changed.

"Leave this page out of new PDFs", or Delete in the thumbnails, leaves the
current page out of the page list that new PDFs propose, and marks its
thumbnail "left out"; the same again keeps it. "Turn this page in new PDFs"
turns it a quarter clockwise each time, and its thumbnail shows by how much.
"Insert a blank page after this page" puts a blank page after the current
page in new PDFs, one more each time, and its thumbnail shows how many;
they follow the page when it is dragged, stay in its place when it is left
out, and "Remove blank pages after this page" takes them away. Like the rest
of the arrangement, they stay in the tab and go into the file with "Save
page changes into this PDF".

"Split into several PDFs" proposes the document in two halves, such as
"1-6 / 7-12": "/" separates the new files, and each part is a page list as
above. It then asks for one name, such as "book.pdf", and writes each part
beside it as "book-1.pdf", "book-2.pdf" and so on. When one of those files
already exists, nothing is written until you agree to replace them.

"Point outline entry at this page" points the chosen outline entry at the
current page. Pages merged in from another PDF keep its crops when it is open
in a tab that has been shown, and crops carry over when marks are saved into
the PDF.

"Save marks into this PDF" writes the marks, filled-in fields and
annotation changes into the open file itself, as the annotated copy would
hold them. The first time
for each document it asks for confirmation; no backup is kept. The new
file is written beside the original, keeps its permissions and then
replaces it, so a failed save leaves the original as it was. The marks then
live in the file, so they are removed from the viewer's private state and
the document reopens. Encrypted and repaired documents are saved into as
the annotated copy describes, with its form values and annotation changes.

"Save page changes into this PDF", or the Save button in the toolbar, writes
the pages as you arranged them into the open file itself: in the order the
thumbnails were dragged into, turned and cropped, with the edited outline,
and without the pages left out, which are then gone from the file. It asks
for confirmation every time, and on a signed document warns that the
signatures will no longer be valid. As with marks, the new file is written
beside the original, keeps its permissions and replaces it only if the
original has not changed; no backup is kept. The document then reopens at
its first page. The tab's marks and annotation changes follow their pages to
their new numbers, and to where they now show on a turned or cropped page;
those on pages left out are removed, and the question says how many. Filled-in
fields keep their values. Encrypted documents are refused here, since rewriting one would give it an owner
password nobody knows; save their pages as a new PDF instead. The button is dimmed until a page has been dragged,
turned, left out or cropped, or the outline edited.

Digital signatures are checked when a signed document opens, offline and
without running anything from the document. The status line says the
document is signed, and Details lists each signature at the top: whether
the document is unchanged since signing, the signer, the time and the
reason, and whether it was changed later in ways the signature permits.
An intact signature reads "Signed, document unchanged; signer not verified"
until its signer leads to a certificate you trust. Use "Trust a certificate
for signatures" from the commands (F1) and enter the path of a PEM or DER
certificate file, such as your organisation's root. The certificates are
copied into the private state folder, so the file can move afterwards, and
every open document is checked again. Signatures they cover then read
"Signature valid", with "revocation not checked" when the document carries
no revocation data for them. The certificate authorities this computer
trusts count as well, unless you turn "Trust this computer's certificate
authorities" off (setting `system_trust`). The viewer never goes online by
itself: "Check revocation online" asks the authorities named in the signers'
certificates whether those certificates are revoked, for the current
document only, and checks again with the answers; covered signatures then
read "revocation checked online". This tells those authorities which
certificate you are checking. Nothing fetched is stored. "Check revocation
online whenever signatures are checked" (setting auto_revocation, off unless
you turn it on) does the same for every signed document as it opens. "Stop
trusting all certificates" removes them again, and "Trusted certificates"
lists them by name, issuer, expiry and fingerprint; Delete removes the
chosen one. A signer that does not lead
to a trusted certificate stays "not verified", not "not valid": "not valid"
means the document changed, was changed in a way the signer did not permit,
or a certificate is revoked.

Ctrl+P, or "Print" from the commands, prints the document. The Print dialog
is drawn as Files' own: a titled panel with the document's name, a row per
setting with step buttons, and Print and Cancel. It lists the printers found
and starts on the system's default; Up and Down, or a click on a row, choose
it, and Left and Right or its step buttons change the printer, copies, two-sided printing,
whether marks and filled-in fields are printed, the paper (A4, A3, A5, US
Letter, US Legal or the printer's own), portrait, landscape or automatic,
fitting the paper or the actual size, 1, 2, 4, 6, 9 or 16 pages per sheet,
and booklet printing; the page row takes a list such as 1-3,7 (empty means
every page). When the window is wide enough the dialog shows a preview of a
sheet side as it will print, and Page Up and Page Down step through the
sides. Enter or Print prints; Esc, Cancel or the close button cancels. A booklet has two pages a side, both sides
turned on the short edge, ordered so the folded sheets read in order, with
empty pages added to make a multiple of four; the viewer puts its sheets
together as 300 dpi pictures. On
Linux and macOS the document goes to CUPS's lp, so the printer's own filters
draw it: the PDF itself, or with marks a temporary copy holding them, deleted
once lp has it. An encrypted document goes as page pictures at 300 dpi, after
asking for its password if it needs one. On Windows every sheet side is put
together by the viewer and printed as a picture of up to 300 dpi, with the
paper, orientation and sides asked of the printer's driver. A document whose
permissions do not allow printing cannot be printed.

"Mark areas to redact" from the commands marks areas of a page to redact: click
two opposite corners of each, and it is drawn in red. "Save redacted copy as"
then writes a new PDF of every page from which what lies under the areas is
removed, not only covered, and each area is painted black: the words (the
text around them stays in place), the pixels of pictures on the page, hidden
objects, alternate text and the notes over an area. The open document is not
changed. The areas last until the tab is closed, and "Remove areas to redact"
forgets them. Pages that cannot be read in full are refused, as are encrypted
documents whose permissions forbid changing them; a repaired document is
redacted as it was repaired. Check the copy before sharing it: vector drawings
under an area are covered, not removed.

"Save smaller copy as" from the commands writes a new PDF of every page that
takes less space: what the document does not use is left out, its data is
compressed again, and pictures shown finer than 150 pixels per inch are scaled
down to that and saved as JPEG at medium quality. The settings panel chooses
the resolution, from 72 to 300 pixels per inch, and the quality: low, medium
or high. Batch copies use the same settings. "Save smaller copy, keeping
pictures, as" does the same but keeps every pixel of the pictures. The open
document is not changed. A repaired document is copied as it was repaired.

"Save flattened copy as" from the commands writes a new PDF whose comments and
form fields are part of its pages, so nobody can change, move or remove them.
Your marks, the field values entered in the tab and your changes to the
document's own comments are written in first, as "Save a copy" would; then
every comment and field is drawn into its page as it looks and taken off. Links
stay, the form is left out, and hidden comments and pop-up notes are left out
undrawn. The open document is not changed. Encrypted documents are flattened
when their permissions allow changing them, and the copy stays protected as the
other copies do.

"Save fast web view copy as" writes a new PDF laid out so that a browser
fetching it over a network can show the first page before the rest has
downloaded: the first page and what it needs come first in the file, then the
other pages in order, with the hint tables readers use to fetch a page. Your
marks and filled-in fields are written in first. Older revisions and anything
nothing uses are left out, so the copy can be a little smaller or larger than
the open file. A protected document stays protected: the copy opens with the
password the document opened with and allows what it allowed, as the other
copies do. The open document is not changed.

"Sign a copy as" from the commands signs a new PDF with your key: it asks for
the path of your key file (PKCS#12, .p12 or .pfx), the path of the new PDF and
the key file's password. The copy gets your marks and an invisible signature
on page 1 over the whole file; readers such as Acrobat or pdfsig can check it.
The password is used for that one signature and never kept. RSA, ECDSA and
Ed25519 keys are accepted; Ed25519 signatures follow ISO/TS 32002, which many
readers cannot check yet. The open document is not changed. An encrypted
document is signed if its permissions allow filling in forms or adding notes:
the viewer asks for its password first, then the key file's, and the copy stays
encrypted with the document's own key.

New PDFs written from an encrypted document, by arranging, merging, splitting,
redacting or making a smaller copy, ask for its password and stay protected:
the copy opens with the same password, has the same permissions, and gets
AES-256 encryption and an owner password nobody knows, so nobody can lift its
restrictions with the copy. With the document's owner password the copy's owner
password is that one. A command its permissions forbid is dimmed, such as
arranging pages when assembling is not allowed. A document to merge in that is
encrypted is refused unless it opens with owner access.

"Save a copy with a password as" writes every page to a new PDF that opens only
with a password you give. A second password, for changing permissions, is
optional: with one, the copy can be printed, filled in and annotated but not
copied from, changed or rearranged; without one, whoever opens it may do
everything. "Save a copy without a password as" writes an encrypted document's
pages to a PDF that opens without one. Both need the owner password when the
document is encrypted. The passwords are used for that one copy and never kept.

Four commands write a copy with text on every page. "Save a copy with a footer
as" first offers "Page {page} of {pages}" to change or keep, "Save a copy with a
header as" the file's name, and "Save a copy with a watermark as" DRAFT, set
faint and grey across each page; then each asks for the new PDF's path. In the
text, {page} becomes each page's number, {pages} the page count and {bates} its
Bates number. "Save a copy with Bates numbers as" asks for the first page's
number, such as 000001, whose digits give every number's width, and puts the
numbers in each page's lower right corner. Latin text is set in Helvetica. Text
in other alphabets, such as Arabic, Urdu, Hebrew or Greek, is shaped and set
right to left where it should be, in the bundled DejaVu Sans, which is embedded
in the copy; when DejaVu Sans lacks a letter (Urdu's ہ, for one), the first of
Noto Sans Arabic, FreeSerif, Arial or Segoe UI found that has every letter is
used instead, and the copy is refused when none has. An encrypted document's
copy keeps its protection, and its permissions must allow changes.

"Save a copy with a picture as" puts a picture, such as a logo or a scanned
signature, on a page. Click two opposite corners of its box on the page, holding
Shift on the second to put it in the same place on every page; Escape or the
command again stops. Then give the path of a PNG, JPEG, GIF, BMP, TIFF, WebP or
SVG file: while the new PDF's path is asked for, the picture is shown in its box
on the page as the copy will have it, fitted with its proportions kept and
centred, and transparent where it is. While it is shown, Alt and the arrow
keys move its box five points, Alt, Shift and the arrows make it wider or
taller (Right and Up) or narrower or shorter (Left and Down), and Alt and
Page Up or Page Down fade it ten percent at a time, down to 10; the field
names its opacity and size. A file that is no picture is reported
there. The open file is not changed.

"Export comments as" writes the document's own comments, as the tab changed
them (removed ones left out, new texts, colours and places taken), and the
highlights, notes and drawings to an XFDF file, or an FDF file when the path
ends in .fdf, which Acrobat, Okular and other PDF readers import. Pop-ups,
links and form fields are not comments and are left out. "Import comments from" reads such a file, up to 16 MB, on a
background task and adds its annotations as marks, as one step to undo; the
message says how many were added and how many of other kinds, or on pages the
document lacks, were left out. Neither command writes the PDF.

"Compare with another version" from the commands asks for the path of
another PDF, such as an earlier version of the open one, and compares their
words and their drawing on a background task; neither file is written. The
changes appear in the sidebar's Changes section (F4 cycles to it), each with
its page and the words before and after, or "Drawing" where the pictures,
lines or colours differ. Choosing one goes to its page, where added words are
tinted green, changed words blue, a red bar marks where words were removed,
and amber marks a part of the drawing that changed. Pages of the same number
are drawn at 48 dots per inch and compared; a difference already shown as a
word change is not shown again, and a page only the open document has, or
whose size changed, is one drawing change. Annotations are not compared, the
first 1,000 pages are compared by their drawing, and a file that needs a
password, or has more than 500,000 words, is not compared. At most 4,000
changes are listed. The changes last until the document is reopened.

"Check PDF/A" from the commands checks, on a background task, whether the
document meets the PDF/A level chosen under Export in the settings, PDF/A-2b
unless another is chosen, and the message names the level and what keeps the
document from it, each with the first page it is on: fonts not embedded,
colours without an output profile, actions PDF/A forbids, comments without an
appearance and the like, and whether a copy can fix them. Only the rules the
viewer knows are checked, so a document that passes may still fail a full
validator such as veraPDF. "Save PDF/A copy as" writes a new PDF that meets
them: your marks and filled-in fields are written in first, then the copy
gets XMP metadata naming the level that agrees with its document information,
an sRGB output profile, the standard fonts embedded from the fonts the viewer
ships, forbidden actions removed, simple appearances for notes and form
fields without one, and every comment printed. The copy is not protected, as
PDF/A asks, so a protected document needs its owner password. A document with
problems a copy cannot fix, such as CMYK colours without a CMYK profile or
fonts that are neither embedded nor standard, is refused, the message naming
them, and nothing is written. The open document is not changed.

The levels differ in what they allow. PDF/A-1b is based on PDF 1.4: its
copies are PDF 1.4 with the standard fonts embedded as CFF programs, and a
document with transparency, JPEG 2000 pictures or layers is refused, as
PDF/A-1 has none of them. PDF/A-2b is based on PDF 1.7 and allows all three
but no attached files. PDF/A-3b also keeps attached files: the copy describes
each one and names it as belonging to the document. PDF/A-2u and PDF/A-3u are
PDF/A-2b and -3b with all text mapped to Unicode, so it can be searched and
copied: a document with text that maps to nothing, such as math symbols whose
font gives no Unicode, is refused, and a font whose text the viewer can read
only from the font program itself gets a Unicode map in the copy. PDF/A-2a
and PDF/A-3a also ask for the document to be tagged: a structure tree that
every painted part of each page belongs to, or is marked as decoration,
structure types that are standard or mapped to one, and the document's
language. A copy cannot add tags, so an untagged document is refused at
these levels; a tagged one keeps its tags, marks and language in the copy.
PDF/A-1a asks for the same of a PDF/A-1b copy, with its text mapped to
Unicode.

"Check accessibility" from the commands checks, on a background task, the
document against the accessibility rules of PDF/UA-1 that can be judged from
the file, and the message names each problem with the first page it is on:
no tags, content outside them, tags of unknown types, pictures and formulas
without alternative text, headings out of order, table and list parts in the
wrong place, comments, links and form fields without a description or
outside the tags, pages whose tab order does not follow the structure, fonts
not embedded, text that does not map to Unicode, no language or title,
protection that keeps assistive technology from reading the text, and the
like. Many rules need a person to judge them, such as whether alternative
text describes its picture or whether the reading order is right, so a
document that passes may still not be accessible. Nothing is written.

"Save accessible copy as" fixes what a copy can: it asks in turn for the
document's language, proposing the interface's (an empty answer keeps the
document's), for its title, shown instead of the file name (empty keeps it),
and, going to each page, for the alternative text of every tagged picture
and formula without one (empty leaves it without), then for the new PDF.
The copy is the document's own bytes with an update after them, the marks
and filled-in fields included; its metadata gets the title too. A protected
document's copy keeps its protection, and its permissions must allow changes.
An untagged document has no pictures to describe; tags cannot be added.

"Save copy with properties as" asks in turn for the title, the author, the
subject and the keywords, each shown as the document has it, then for the
new PDF. Only what was changed is written, in the document information and
the metadata, as an update after the document's own bytes with the marks and
filled-in fields. An emptied answer keeps the old value: a property cannot
be removed this way.

"New PDF from pictures" asks for a folder of pictures, or one picture, then
for the new PDF, then for the paper: each page the shape of its picture, or
A4 or Letter with a margin, turned for a wide picture. A folder's pictures
(PNG, JPEG, GIF, BMP, TIFF, WebP, SVG and other formats Imagelib reads, not
those in its subfolders) become pages in order of their names, each fitted
and centred, and the new PDF opens in a tab. Nothing is written when a
picture cannot be read; the message names it.

"Save copy with attached file as" asks for the file to attach, a description
of it, which may be empty, then the new PDF. The file is read on the writer
task and may be up to 48 MB; an attached file of the same name is replaced.
The document's other attached files are kept.

"Save copy with page labels as" asks for the label ranges, each a page and the
label of its first page, separated by commas: `1 i, 5 1, 20 A-1` labels pages
1 to 4 i to iv, pages 5 to 19 1 to 15, and the rest A-1 and on. The label's
end says how a range is numbered: digits in decimal, i, v, x, l, c, d and m as
Roman numerals in their case, one other letter as letters in its case, and
nothing for the prefix alone; what comes before is the prefix. The first range
starts on page 1 and each starts after the one before. An empty answer removes
the labels.

"Save copy with link as" puts a link over the selected text, on its first
page. Without selected text, it asks for two clicks at the corners of the
link's area on the page, as cropping does; Escape stops. It then asks for the
page the link goes to, or a web address with its scheme such as
`https://example.org/`, then the new PDF.

"Save copy with text field as" and "Save copy with check box as" make a
fillable form (pdflib D94). Click two corners of the field on the page, as
for a link's area; Escape stops. Then give the field a name, without full
stops, and the new PDF. The name also becomes the field's description, which
screen readers read. A text field starts empty and sizes its text to fit; a
check box starts unchecked. Both are drawn with a grey frame, and any PDF
reader fills them, this one included. A name the document already has is
refused, and nothing is written.

"Save copy with radio buttons as" makes a group of buttons of which only one
can be on. Click the first button's corners, name the group, then say what
the button stands for, such as Small. Leave the path empty to click the next
button and give its choice; give the path when the group is complete.
"Save copy with drop-down list as" asks for a name and the list's options,
separated by commas. "Save copy with signature field as" adds an empty field
that a signature can be put in later.

Form fields the document has are listed in Details and can be changed there
like its annotations: "Remove annotation from copies" leaves a field out of
copies, and "Move or resize drawings" drags it or its corners. Signature
fields and read-only fields can't be changed this way.

The document's own links are changed the same way. Choose one in Details
and run "Change link target": it shows where the link goes now, and takes a
page number or a web address in its place. "Remove annotation from copies"
leaves a link out, and "Restore annotation" takes either change back. The
list shows "New target:" or "Removed:" before the link.

"Save copy without attached file as" leaves the attached file chosen in
Details out of a copy, asking only for the new PDF. Files shown only by an
icon on a page stay; every other file is kept.

Sound and video embedded in the document are listed in Details after the
attached files, with their name, type and page. Choosing one, clicking its
place on the page, or "Play sound or video" plays it: video is drawn in the
annotation's place, or centred when it has none. Videolib and audiolib play
them: sound goes straight to the system's sound output (PulseAudio or PipeWire
on Linux, Core Audio on macOS, waveOut on Windows), and the picture is timed by
the sound actually heard, so the two stay in step and a pause stops both at
once. Where there is no sound output, the sound goes to pw-play, paplay or
aplay on Linux, afplay on macOS, or Windows' own PlaySound instead, and is then
only roughly in step. A second
choice or click pauses and resumes it; "Stop sound or video" ends it. Media are
never played on their own, nothing outside the document is fetched, a
document that needs a password cannot have its media played, and the status
bar says when no sound could be played.

Layers (optional content) are listed in Details after the sound and video,
indented as the document groups them, each with "on" or "off", and the
status bar says when a document has any. Enter or a click on one switches it,
and the page, the thumbnails, the text found and the reflow view show the
change at once. In a group of layers of which only one may be on, switching one
on switches the others off. A locked layer cannot be switched, and headings
that only name a group of layers do nothing. The switches last until the
document is reopened. Printing, page images and the text exports follow
them: a printed PDF is a copy that starts with the layers as you switched them,
and the PDF copies keep the document's own settings.

Attached files are listed at the top of Details with their name, size, the
page of a file pinned to a page, and their description, and the status bar
says when a document has any. Enter or a click on one, a click on a file's
pin icon on the page, or "Save attachment" from the commands, asks for a path, proposing the attachment's name with
folders and unsafe characters removed. The path must keep the attachment's
extension, goes through the same checks as exports, and the file is saved
there decoded. The viewer never opens or runs an attachment, and files that
are only linked, not included in the document, cannot be saved.

Form fields can be filled in. A click on a check box or radio button
changes it; a click on a text field or list opens a small dialog (Enter
keeps the value, Esc cancels). Entered values are drawn over their fields
and kept with the document's private reading state, like local marks, so
they come back when the same file is opened again; forgetting the
document's state removes them. The PDF itself is never changed: "Save a
copy with marks and filled-in fields as PDF" writes them into a new file,
with an appearance in Helvetica for text and lists. Values, text boxes and
stamps in other alphabets are shaped and drawn in an embedded font, as for
headers and footers. Without writable state
(a second window, or no free state slot) values stay in the tab only, and so
do an encrypted document's values and annotation changes, which are never
written to the private state. Read-only, password, signature and push-button
fields are left alone, and nothing is submitted or calculated. Screen readers see the fields as check boxes, combo boxes and
text inputs and can activate them.

"Save this page as an image" writes the current page as PNG, JPEG or TIFF, as
the path's ending says (.png, .jpg or .jpeg, .tif or .tiff). It uses the image
resolution chosen under Export in the settings: 72, 150 (the default), 300 or
600 DPI, less for a page that would exceed 16 megapixels. JPEG is saved at
quality 90; TIFF is lossless RGB, Deflate compressed, with its resolution
recorded. The page is drawn without the local marks and as
the PDF draws it, whatever the view's rotation or dark mode. "Save a copy
of the PDF" writes the file's bytes unchanged. Both reopen the source and
check that it is still the same file, asking for an encrypted document's
password; the image follows the document's permission to copy text, and the
copy of an encrypted document stays encrypted.

"Save every page as images" writes each page the same way to a file of
its own: for book.png, page 1 goes to book-1.png, page 2 to book-2.png and so
on. Every name is checked first, so a file already there stops the export
before anything is written unless you agree to replace it. "Save the text as"
writes the text of every page to one file, without hidden text or the text of
comments; a page whose text cannot be read is left empty. The path's ending
chooses the format: .txt is UTF-8 text with a form feed between pages; .html
(or .htm) a web page, .rtf rich text and .docx a Word document. These three
keep paragraphs and headings, recovered from the lines' sizes and the gaps
between them, join a word broken by a hyphen at a line's end, and put a rule
or page break between pages. They keep the look of the text too: each run in
its font family, size, weight, slant and colour, where the font is not on the
reader's computer a common one of its kind (sans serif, serif or fixed width).
A page set in two columns is written in two; lines whose cells line up, two to
twenty of them for at least two rows, become a table; and pictures are cut from
the page as PNG at 150 DPI, at their size on the page, where they stand in the
text. Links, lists and footnotes are not recognised. A path ending in .csv or
.xlsx writes a spreadsheet instead: each table's cells go in cells of their own,
every other heading or paragraph in a row of one cell, and pictures are left
out. A CSV file (UTF-8, commas between cells) has an empty row between pages;
an Excel workbook has a sheet for each page, named "Page 1" and on. Both
follow the document's permission to copy text.

Ctrl+K copies a region as an image: click two opposite corners and the
pixels shown there, highlights included, go to the clipboard as PNG. Linux
uses wl-copy on Wayland and xclip on X11; macOS uses osascript. Windows
puts it on its clipboard as a bitmap with the PNG beside it, through
Hostkit, untried on Windows so far. Documents that forbid copying text
forbid this too.

F12 reads the shown page aloud, and each page you turn to after it, with the
system's speech program: spd-say from speech-dispatcher on Linux and say on
macOS, and Windows' own speech service, reached through Hostkit and untried
on Windows so far. F12 again stops it. Documents whose
permissions forbid text extraction for accessibility are not read.

Ctrl+Alt+R (Cmd+Alt+R on macOS), or "Reflow text" in the command menu, shows
the page's text instead of the page: in one column of at most 72 characters,
wrapped to the window, for a small window or a large interface text size.
Headings and titles stand out in colour, a table is a row of cells to a line,
and a page of two columns is read left column first. The arrow keys and the
wheel scroll it, Page Up and Page Down turn pages as before, and Esc or the
same keys again show the page. Its lines are given to screen readers as text.
Pictures are not shown. Documents that forbid copying text do not allow it.

SyncTeX: when a PDF has a .synctex.gz or .synctex file beside it, Ctrl+click
(Cmd+click on macOS) on the page shows the source line that produced it. Set
the source editor in the settings panel to open that line instead, for example
`code --goto %f:%l` or `emacsclient +%l %f`; %f is the file and %l the line,
and arguments are split at spaces. For the other direction, an editor can run
`pdf_viewer --forward LINE:FILE document.pdf` to open the document at that line.

The desktop attempts an empty password first. Enter a requested password in
the masked field and press Enter. Esc cancels the attempt. The strict and
repair control reopens the file with the opposite recovery policy.

`bin/pdf_viewer --headless-gui tests/fixtures/basic.pdf` builds an actual
reader submission without a window. The corresponding `--live-smoke`
requires a desktop surface and readback. The AUnit reader test can exercise
Vulkan with the headless surface extension independently of that window.

Ctrl+G accepts a physical page number. The status bar shows its PDF label
when present. Alt+Left and Alt+Right follow navigation history. F4 or a click
on the sidebar heading cycles thumbnails, combined document details,
outline, annotations and fields, local marks and search results. The
combined view includes links and metadata. Use Up, Down and Enter to
choose and activate a row. Ctrl+I,
the toolbar's information button or the Info toggle at the right end of the
bottom bar opens the information pane at the window's end beside the page, as
Files shows its own: the document's name, then its file size in kilobytes and
bytes, its pages, its protection and permissions, and its details (PDF version,
repairs and the document's own properties), each under a bold label. The wheel
scrolls the pane; its close button, the toggle or Esc close it. The pane stays
open across tabs and narrows the page, which a fitted zoom follows.

The sidebar looks like Files' folder tree: a bordered panel with a title band naming its section, a close
button at the band's right end that hides it, rows shaded as Files shades its rows when chosen, pressed or
under the pointer, and a scrollbar showing where the rows or thumbnails are while they go on past the panel.
The scrollbar shows the place only; the wheel and the keys move it.

The sidebar's thumbnails grow with the sidebar, from 96 pixels up to 256. The wheel over them scrolls them
without changing the page. After a click on a thumbnail, or after F4 or "Page thumbnails", Up and Down go to
the page before or after in the thumbnails' order, Page Up and Page Down a screenful, Home and End the ends;
Enter, Esc or a click on the page gives the arrows back to the page.

Ctrl+E, the toolbar's overview button or "Page overview" in the commands shows every page's thumbnail in a
grid in place of the page. The arrows choose a page, Enter or a click shows it, and Esc, Ctrl+E or the button
closes the grid. The toolbar, the tabs and the bottom bar keep working while it is shown.

A web link requires a second, explicit Enter after the confirmation
frame appears. Esc cancels. Ctrl+C copies the address if permitted.
Browser launch is limited to short, fully displayed ASCII HTTP(S)
addresses. Hostkit calls gio on Linux, open on macOS and the native URL
handler on Windows. Document actions,
opening attachments and form submission are disabled.

## Find and select text

Ctrl+F opens search, drawn as Files' filter field with a chip beside it for
each option. Click a chip, or use F2 for literal matching, F3 for whole words
and F4 to include or omit invisible text; a chip is lit while its option is
on. Enter starts the search. Outside the
dialog, Ctrl+J opens the results sidebar. F3 and Shift+F3 navigate results
and Esc cancels. Search follows
pdflib's heuristic reading order. Scans with no embedded text need OCR
outside the viewer. An incomplete scan cannot establish a wrap.

"Search folder" from the commands searches the PDFs of a folder, and of the
folders inside it, for a text. It asks for the folder, then for the text; case
and line breaks do not matter. The search runs on a background task and opens
no file with a password, so protected and damaged files are counted as not
searchable, and hidden folders and links are passed over. The places found are
listed with the file's name, the page and the text as the page has it; Enter
opens the file at that page, or brings it forward if it is open. At most 500
PDFs eight folders deep are searched and 200 places kept, 20 from one file;
the message says so when a bound was reached.

"Batch copies" from the commands makes one kind of copy of every PDF in a
folder and the folders inside it: PDF/A copies at the level the settings
choose, smaller copies, fast web view copies, flattened copies, copies with
passwords or copies with a watermark. It asks for
the folder, then for the folder the copies go to, which is made if it does
not exist, then for the kind of copy: copies with passwords ask for the
opening password and the permissions one, as one protected copy does, and
wipe them when the batch ends; a watermark asks for its text, which goes
across every page. Each copy goes under the same path
below that folder as its source below the first one. The batch runs on a
background task; protected, damaged and too large files are passed over, no
file is replaced, and the sources are not changed. The message counts the
copies written, the files a copy of that kind cannot be made of, such as a
document PDF/A cannot fix, and those passed over. The files are found as
"Search folder" finds them, and copies already below the target folder are
not taken again.

Use Shift+drag for text selection, Shift+Left or Right for caret ranges,
Shift+Page Up or Page Down for adjacent pages, and Ctrl+A for the current
page. Ctrl+C copies permitted text. Esc clears the selection. Selection is
bounded to 32 pages, 4096 highlighted clusters and 256 KiB of UTF-8.
Fixed-size appearance geometry is suppressed where ordinary PDF coordinates
cannot safely describe the rendered text.

## Local state

Ctrl+D bookmarks the current position. Ctrl+N adds a note. With text
selected, Ctrl+H highlights it. Ctrl+B opens local annotations. Use
Up and Down to choose a mark, Enter to visit it, E to edit its note,
C to cycle amber, green, blue, pink, red and black, or
Delete to request removal. Ctrl+F in the list finds marks by the text of
their note, page label or quoted excerpt, ignoring case; Enter or Down
returns to the found marks, and Esc leaves the find. F1 includes recent files, JSON and Markdown
export, and separate commands to clear recent paths, reset marks or delete
reading state. Deleting reading state does not remove a PDF or export.
Ctrl+U undoes the last change to the marks (adding, editing, recolouring,
removing or resetting them, and drawing) or to the document's own
annotations, and Ctrl+Y makes it again, up to 32 changes per document while
it is open. Ctrl+Z stays the zoom field.

"Reply to comment" answers a note. Choose the note in the sidebar's local
annotations, or one of the document's own comments in Details or
Annotations, and type the reply. It is a note of its own, listed indented
under what it answers, after the replies before it; removing a note
removes its replies with it. Copies and "Save marks into this PDF" write
replies as notes that answer their note (/IRT), so other PDF readers show
the thread; a reply to a comment that copies leave out is kept as a note of
its own. The document's own replies are indented in Details, and XFDF and
FDF comment files keep threads both ways.

"Set review status" gives the chosen note or comment a status, and each
time it runs moves it on: Accepted, Rejected, Cancelled, Completed, then No
status. The status is a reply carrying it, listed as Status under what it
answers, and copies write it as other PDF readers do, as a hidden reply with
/State and /StateModel. The document's own statuses are read too, and XFDF
and FDF comment files keep them.

"Change note icon" moves the chosen note's icon on: Comment, Key, Note,
Help, New paragraph, Paragraph, Insert. The marks list shows it, and copies
and comment files write it as /Name, so other PDF readers show the same
icon. The viewer itself doesn't draw local notes on the page.

"Filter comments" lists in Details and Annotations only the comments whose
kind, author, status or text holds the words typed, ignoring case; Details
now shows each comment's kind or status and its author before its text.
Running it again shows the current words selected, so typing replaces them
and an emptied field lists every comment. The filter
belongs to the tab and isn't saved. The marks list's find field also matches
a mark's kind, status and icon, and S in the marks list moves its order on:
as kept, by page, by date with the newest first, then by kind. Replies stay
under their note, and the order lasts while the viewer is open.

"Sort comments" moves the order of the comments in Details and Annotations
on: page order, author, date with the newest first, kind, then status. Each
reply stays under what it answers, comments without an author, date or
status go last, and comments that sort the same keep the page's order. Like
the filter, the order belongs to the tab. Both panels show one page at a
time, so sorting works within the page.

"Save comment summary as" writes a new PDF listing the comments page by
page: the document's own first, each with its kind, author, date and text
and its replies set in under it, then your marks with their notes and quoted
text. Pages without comments are left out. "Save pages with comment summary
as" writes every page followed by the summary of its comments on pages of
their own. The summary is set in DejaVu Sans, so Greek and Cyrillic are kept;
right-to-left text is set left to right, without joining letters.

F1 also has nine drawing tools: Draw freehand, Highlighter pen, Draw a
rectangle, Draw an ellipse, Add a text box, Draw a line, Draw an arrow,
Draw a polygon and Add a stamp.
With one chosen, drag on any page in view, in continuous layouts too: ink
follows the pointer as a smooth curve, on screen and in annotated copies
alike, the highlighter pen draws a wide 12-point stroke that
the text shows through, a shape or line spans from where the button went down to where it
came up (an arrow points to the latter), and a text box then asks for its
text, which wraps inside the box. Choosing the tool again or Esc puts it
down. Change the pen colour cycles amber, green, blue, pink, red and black,
and Change the pen width cycles 1, 2, 4 and 8 points; new drawings take
both, and the pen is remembered with the preferences.

Draw a polygon takes a click at each corner; a click on the first corner or
Enter closes it. Add a stamp takes a dragged box, then proposes the last
stamp's text, APPROVED at first, which Enter accepts or typing replaces.
In the annotated copy a stamp whose text names a standard PDF stamp, such
as Approved, Draft or Confidential, carries that name too.

"Sign with picture" puts your signature picture on a page as a mark. The
first time it asks for the picture's path (PNG, JPEG, GIF, TIFF, WebP or
SVG; a PNG with a transparent background sits cleanly on the text), which
is kept with the preferences: only the path, never the picture. After that
it goes straight to placing: click where the signature goes, and it is put
there, fitted into 150 by 75 points with its proportions, about 5 by 2.5
centimetres. Move or resize drawings is then on, so dragging the signature
moves it, a corner resizes it, Delete removes it and Escape ends; Escape
before the click stops signing. "Choose signature picture", or the
Signature picture field in the settings, picks another picture, and the
settings' signature opacity fades new signatures. A signature is saved with
the other marks, so "Save marks into this PDF" and every copy with marks
carry it, as a stamp annotation drawing the picture. Its picture is read
when the copy is written: if the file has gone, nothing is saved and the
message says so. Comment exchange files (XFDF, FDF) leave signatures out.
The page shows the signatures made with the current signature picture;
ones made with an earlier picture are outlined.
Instead of a picture file, "Type signature" takes a name and sets it in a
flowing italic as the signature picture, then goes straight to placing;
the italic is the best the system's fonts have (Z003 or URW Chancery where
installed, else Brush Script or Segoe Script, else the system's cursive or
serif face). "Draw signature" turns the pen on: draw the signature on the
page, then press Enter, and the strokes become the signature picture and a
signature mark where they were; Escape stops. Both are kept as small SVG
files in a signatures folder beside the preferences, a new file each time,
so signatures already placed keep their own picture.

Move or resize drawings is one more tool. With it, drag a drawing to move
it, one of its corners to resize it from the opposite corner, or the middle
of a side to resize it one way from the side across; the held drawing shows
eight handles, and Delete removes it. Ctrl+U undoes a
move, resize or removal like any other change.

Drawings are marks like the others, listed in local annotations,
where C cycles their colour too, and the annotated PDF copy carries them as
ink, square, circle, free text, line and stamp annotations.

Live sessions store preferences and per-digest data in the Hostkit config
directory under pdf_viewer. A second instance uses read-only state when the
nonblocking lock is held. Exports are plaintext and require an explicit path
with the matching .json or .md extension. Protected files retain geometry
and user notes without extracted quotes. State files are private, not
encrypted. Avoid placing sensitive information in notes.

## Language and access

F7 cycles dark, light and high contrast themes. F8 cycles the system locale,
English, German, Danish, French, Spanish, Swedish, Norwegian, Dutch, Italian, Portuguese,
Finnish, Hebrew, Persian, Urdu, Yiddish and Arabic. Arabic, Hebrew, Persian, Urdu and Yiddish
lay the window out right to left. Letters the interface's font lacks, such as Urdu's heh goal
and yeh barree, come from the system's fonts (Noto Sans Arabic UI on Linux). The page image keeps its original orientation. F9 edits Ctrl+1 through Ctrl+9 and Alt+A through Alt+Z. Choose
a slot with Up or Down, change its action with Left or Right and save with
Enter. Delete clears the slot. Duplicate assignments are refused. Use Esc to return without saving.
On macOS use Command in place of Ctrl.

In the recent files list, Delete followed by Enter removes the selected
path from the list. The PDF stays on disk. In search, notes, export paths,
page and zoom fields, use Home, End or arrows with Shift to select and
Ctrl+A/X/C/V to select all, cut, copy or paste. Password entry is separate.

The live window uses Guikit's accessibility session. Page text is available
to assistive technology only with the corresponding document permission.
A missing bridge is a release blocker. The headless tree test verifies
application behavior independently of any native screen reader.

See [PDF support](docs/PDF_SUPPORT.md), [security](docs/SECURITY.md),
[state format](docs/STATE_FORMAT.md) and [verification](docs/TESTING.md)
for limits and reproducible development checks.

## Distribution

[Release instructions](docs/RELEASE.md) cover the Linux prefix package,
platform installers, native desktop checks and the mandatory quality report.
Use a release-profile build for packaging. No platform is release-qualified.
