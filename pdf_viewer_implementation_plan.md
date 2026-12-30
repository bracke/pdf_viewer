# PDF Viewer — native Ada desktop application

**Proposed app name:** PDF Viewer  
**Proposed Alire crate / executable:** `pdf_viewer`  
**Status:** implementation baseline; not yet implemented  
**Primary reference application:** `bracke/books`  
**PDF engine:** `bracke/pdflib` 0.1.0-dev, audited at main revision `baa8d47989a0d78d65f1a6061c8b1f27a5fe07f3` (23 December 2026)

## 1. Mandate and scope

Build a separate, native Ada 2022 GUI executable that opens PDFs in place, displays their original fixed
page layouts, and provides a comfortable reading and research experience. Make it a sibling of Books,
Files and Archive, not a second PDF engine or an EPUB reader. Keep one application crate plus the usual
test and tool subcrates. No new library or repository beyond this app is assumed necessary.

Books is the primary application template: its document tabs, reader chrome, commands, chooser, settings,
persistent marks, accessibility and release structure should be recognizable. Unlike Books, PDF Viewer
does not lay out or reshape document text. The PDF format, fonts, graphics, text mapping and navigation
semantics belong entirely to pdflib. Reuse shared facilities in their proper owning crates. Adapt
app-specific source from Books only where appropriate; do not make Books a dependency of PDF Viewer.

The application must work offline, and contacts the network only through "Check revocation online" (below). It
must not alter, save over or manage document copies, offer editing
of document content, or maintain a PDF library/catalogue. A bounded recent list and per-document reading
state are not a catalogue. There is no folder scanning, network synchronization, telemetry or OCR.

### 1.1 V1 user-facing capability

- Open one or more local PDFs via command line, file chooser, drag-and-drop and operating-system
  file association; separate tabs; reopen recent paths; recover from independent open failures.
- Open standard-security-handler encrypted PDFs with the appropriate password, including empty-user-
  password documents. Show security/permissions and provide a masked asynchronous password prompt.
  Repair damaged documents in memory using pdflib's bounded repair mode, visibly identify repairs,
  and offer strict structural opening without repair.
- Fixed-layout single page, facing pages (cover separate option), and smooth vertically continuous
  scrolling; horizontal pan for oversized pages, fullscreen and focus mode.
- Exact physical page count and 1-based page number. Show PDF page labels when available, distinctly
  from physical indices; navigate first/last/previous/next page or by explicit page index.
- Fit width, fit page, actual-size/100% viewing convention, zoom presets and arbitrary bounded zoom,
  pointer-anchored zoom, user rotation in 90-degree increments, mixed page sizes and orientations.
- Virtualized page thumbnails, document outline, internal links, navigation history, information panel.
- Select and copy the Unicode text and geometry exposed by pdflib; asynchronous document search with
  case folding, NFC equivalence, whitespace normalization, whole-word option, result navigation and
  visible result highlights. Search invisible text already present in scanned PDFs when enabled.
- Read existing static annotations and form values as inert data, including pdflib's generated fallback
  appearances. Local bookmarks, highlights and notes stored independently of the PDF; export these
  reading marks as UTF-8 JSON or Markdown subject to the document access policy in §5.3.
- Restore reading position, view mode, zoom, rotation and preferences for an unchanged document;
  manage/delete local reading data without touching the PDF.
- Consistent Books-style themes, input handling, configurable shortcuts, localized menus, status,
  diagnostics and accessible reading/navigation controls.
- CPU PDF rasterization by pdflib, including JPEG 2000 and JBIG2 scans, ICC rendering intent and
  supported bitmap glyphs; Guikit Vulkan presentation, not a second GPU PDF interpreter.
- Explicit warnings for unsupported, incomplete, substituted-font and approximate results. Never hide
  partial pages behind a success indicator. Scanned pages without text remain viewable, not searchable.

### 1.2 Deliberate exclusions and boundaries

User decision 2026-12-25: one exception to the following list. "Save a copy with marks as PDF annotations"
writes a new, user-chosen file holding the source's bytes unchanged plus one incremental update with the
local highlights and notes (pdflib SPECIFICATION D41). A later decision
(2026-12-26, below) admits encrypted and repaired documents. A second user decision the same day extends it to form filling: values entered in text,
choice, check box and radio fields are held in the tab, drawn over their fields and written into that copy
(pdflib SPECIFICATION D42). Read-only, password, signature and push-button fields are never filled, nothing is
submitted, calculated or run. A further decision keeps entered values in the document's private local state
beside its marks (at most 512 values of 4 KiB each, never for encrypted sources), restored when the same
digest opens again and removed with that state. "Save this page as a PNG image"
and "Save a copy of the PDF" (the source's bytes unchanged) also write only new, user-chosen files.
A later user decision the same day adds digital-signature verification through pdflib's
Signatures.Get_Signatures (pdflib SPECIFICATION D40), checked once per opened document on a worker with no
trust anchors, no network access and no document actions. Details lists each signature's verdict, signer,
time and reason; without anchors a signer is never reported as trusted. A further user decision lets the user
trust certificate files (PEM or DER); their DER is kept, named by its SHA-256, in the private state folder
(certificates are public data, not credentials) and passed to the check as trust anchors, so a signer that
leads to one is reported valid. Another lists attachments through pdflib's Attachments package (pdflib
SPECIFICATION D43) and saves a chosen one, decoded, to a new user-selected file with the attachment's own
extension, through the export path checks; attachments are never opened, launched or interpreted.
A further decision adds drawn marks: freehand ink, rectangles, ellipses, text boxes, lines and arrows, each with
a colour and a line width, kept in the same local state with their strokes in canonical page space and written
into the annotated copy as /Ink, /Square, /Circle, /FreeText and /Line annotations (pdflib SPECIFICATION D44).
User decision 2026-12-26: annotations already in a document can be changed in the annotated copy only. From the
Details or annotations list, one can be given new text, left out, or restored; the changes are kept in the local
state with the marks, never for encrypted sources, and pdflib writes them in the same appended update (pdflib
SPECIFICATION D45). Widgets, pop-ups, locked annotations and locked text cannot be changed. User decision 2026-12-26: such annotations can also be moved, resized and recoloured in the copy, through
the adjusting tool and the pen colour (pdflib SPECIFICATION D46); locked annotations cannot be.
User decision 2026-12-26: pages can be reordered, left out and merged with another PDF's pages into a new PDF,
from a typed page list or by appending a second file (pdflib SPECIFICATION D47).
User decision 2026-12-26: such new PDFs can turn pages and insert chosen pages of the second file anywhere, keep
page labels, the outline entries of kept pages and named destinations (pdflib SPECIFICATION D48), and the page
list can be proposed by dragging thumbnails.
User decision 2026-12-28: such new PDFs can hold blank pages, "b" in the page list or put after a page from the
commands, each the size of the page before it (pdflib SPECIFICATION D59), and a document's pages can be split
into several new PDFs, one per part of a page list whose parts "/" separates, numbered after the name chosen.
User decision 2026-12-26: pages can be cropped and the outline edited for such new PDFs (pdflib SPECIFICATION D49);
the crops and edits stay in the tab and the open document is not changed.
User decision 2026-12-26: "Save marks into this PDF" is the one command that writes a source. It writes the
annotated copy (pdflib SPECIFICATION D41 to D46) to a new file beside the source, checks the source still has the
fingerprint the marks belong to, keeps its permission bits and renames it over the source; no backup is kept. The
first save of each document in a session asks for confirmation. The document's private state is then deleted,
since its marks are in the file, and the document reopens.
User decision 2026-12-26: signatures can be checked against the certificate authorities this computer trusts
(Truststores, setting system_trust, on by default), and "Check revocation online" is the one network access. Only
when the user runs it for a document, a worker fetches the CRLs and OCSP responses pdflib lists for trusted
signers whose revocation is unknown (pdflib SPECIFICATION D51) through httpclient: at most 16 sources, each URL
once, 4 MiB each and 8 MiB in all, with 5 s to connect and 10 s per transfer, no redirects, cookies or
credentials. The data is used for that check only and never stored. Asking tells each authority which
certificate is being checked. A later decision the same day adds the setting auto_revocation, off by default:
when the user turns it on, every signature check fetches the same way, as each signed document opens.
User decision 2026-12-26: annotated copies and "Save marks into this PDF" also cover encrypted and repaired
documents (pdflib SPECIFICATION D52). An encrypted document's update is encrypted with its own key; its marks
are written with its form values and annotation changes, which since a later decision the same day are held in
the tab: they are never written to the private state, and a state file for an encrypted document that holds
them is not loaded. When the empty user password does not
open it again, the save asks for the password in a masked dialog; Viewer_Copies.Save_Key holds it until that
save takes it, wipes it then, and wipes it when the dialog is cancelled. It is never stored or logged. A
repaired document is reopened with its repair policy, and its update lists every object without /Prev; when
repair rebuilt the page tree from loose pages, the update writes a new tree (pdflib SPECIFICATION D53).

No PDF authoring, editing, flattening, redaction beyond the exception below, embedded annotation creation beyond
the exceptions above, signing beyond the exception below, form submission, password retention, decrypted copies,
opening or launching attachments, multimedia
beyond the exception below, 3D, external PDF references, plugins, document scripting or general-purpose
action execution.

User decision 2026-12-27: sound and video embedded in a document (Screen renditions, Movie, Sound and
RichMedia assets, listed by pdflib D54) are played when the user asks, through videolib and audiolib, never
automatically and never from outside the document. Media are decoded on a player task, never the GUI thread;
videolib's and audiolib's players (Videolib.Players, Audiolib.Playback) play them through the system's sound
output, the video following the frames heard; only where there is no such output does it go to the platform's sound program (pw-play, paplay or
aplay; afplay; PlaySound on Windows) through a temporary WAV file deleted when playback stops. Rendition actions, scripts and media players' own controls
are not run. No script engine or fallback external PDF renderer may be linked or invoked.

User decision 2026-12-28: the user can mark areas of pages for redaction ("Mark areas to redact", two clicks per
area, drawn in red) and save a redacted copy ("Save redacted copy as"), a new PDF of every page from which what
lies under the areas is removed rather than covered, each area painted black (pdflib SPECIFICATION D55): glyphs,
the pixels of images the page draws, images in forms, inline images, hidden objects, alternate text and the
annotations over an area. The areas are held in the tab only, never in the private
state. The copy is written on the writer task with the standard fonts, through the same path checks as other
exports. Encrypted documents, and pages whose content cannot be read in full, are refused; repaired documents are
redacted as they were repaired (pdflib D58).

User decision 2026-12-28: the user can save a smaller copy of a document ("Save smaller copy as", and "Save
smaller copy, keeping pictures, as"), a new PDF of every page without what nothing uses, its streams compressed
again and, unless pictures are to be kept, pictures drawn finer than 150 pixels per inch scaled down to it, as
JPEG at quality 75 or losslessly (pdflib SPECIFICATION D56). The copy is written on
the writer task with the standard fonts, through the same path checks as other exports; encrypted documents are
refused, and repaired ones are copied as they were repaired (pdflib D58).

User decision 2026-12-28: the user can sign a copy of a document ("Sign a copy as"): a new PDF with the tab's
marks, values and annotation changes, signed in the same incremental update with the key of a PKCS#12 file
through pdflib's signed copies (SPECIFICATION D57), as an invisible signature field on page 1. The key file's
path and the new PDF's path are asked for, then the key file's password in the masked entry the document
password uses; the password is held only until the write takes it, used for that one signature and wiped, and
neither the key nor its password is ever written to the private state or anywhere else. Encrypted documents are
refused.

User decision 2026-12-28: "Save page changes into this PDF", from the commands or the toolbar's Save button,
rewrites the open file itself with its pages as arranged in the tab: the dragged order, turns, crops and the
edited outline, without the pages left out, through pdflib's page copies (SPECIFICATION D47, D48, D49 and D58),
so the pages left out are gone from the file. It asks for confirmation every time and warns that a signed
document's signatures will no longer be valid. As for "Save marks into this PDF", the new file is written beside
the original, keeps its permission bits and replaces it only when the original still has the fingerprint the
tab opened; no backup is kept. The tab's marks and annotation changes follow their pages into the private state
of the new file: to the page's new number and, through its default user space, to where they show on it turned
or cropped. Those on pages left out are dropped, and the question says how many; field values stay. Encrypted
documents are refused.

Standard security handler revisions 2–6, native JPEG 2000 Part 1 and JBIG2 are now implemented by
pdflib. Their documented limits, public-key/other security handlers, unsupported codec extensions,
colour approximations and other unsupported features remain governed by the *actual* pdflib
capability matrix. Do not equate opening a file with rendering every page. Never claim ISO PDF,
PDF/A, PDF/X or accessibility conformance.

User decision 2026-12-26: the viewer prints, from a Print dialog (Ctrl+P) that chooses the printer, the pages
(every page or a list such as 1-3,7), copies, two-sided printing and whether marks and filled-in fields are
included. A document whose permissions do not allow printing is refused. The work runs on the writer task,
never the GUI thread. On Linux and macOS the PDF goes to CUPS's lp, with its arguments as a vector, in the C
locale, bounded to 60 seconds and 64 KiB of output: the source itself after a fingerprint check, or with marks
an annotated copy in a private temporary folder that is deleted once lp has it. lp cannot take an encrypted
document, so its pages go as 300 dpi PNG pictures, after the same masked password prompt as saving; the
pictures are deleted too. Windows has no program to hand a PDF to, so every page goes to the printer as a 300
dpi picture through Hostkit.Printing (GDI). The printer list comes from lpstat or EnumPrinters. User decision
2026-12-27: the dialog also chooses the paper, orientation, fit or actual size, 1 to 16 pages per sheet and
booklets, and previews each sheet side. CUPS gets these as lp options; a page list printed several to a sheet
goes as a PDF of those pages, because number-up counts sheet pages. Booklets, and every layout on Windows, are
put together by the viewer as sheet pictures. Exporting local reading notes
is included; it does not produce a modified PDF. Local paths come only from explicit user choices.

PDF links are inert descriptors. Internal destinations are handled by application commands for valid
local pages. A literal external HTTP(S) link can be shown and copied; opening it in the default browser
requires a visible confirmation showing the target and a validated Hostkit URL action. Do not resolve
relative links, navigate automatically, fetch the URL, honor arbitrary schemes or launch shell commands.
Reject control characters, NUL, deceptive/ambiguous URI syntax and unsupported schemes. No navigation
on OpenAction, additional actions, chained actions or document-controlled callbacks. The user's own
confirmed browser navigation is not document-resource loading.

## 2. Engineering contract

- Ada 2022 throughout application, tests, fixture generators and project-specific tools. Use Alire/GPR,
  GNAT tooling and existing platform bindings used by Guikit/Hostkit. No custom shell/Python/C/C++
  helpers or foreign PDF/font/image/codec engines. Installer tooling supplied by the target platform
  is permitted under the existing application release conventions.
- All buildable subcrates pin `gnat_native = "=15.2.1"`, matching current Books, Files, Guikit and pdflib;
  verify at foundation. Run compiler, build, proof and documentation commands through Alire. Match
  sibling development build profiles to avoid incompatible shared build artifacts.
- Correctness and security precede performance. Keep range, overflow, validity and assertion checks.
  Checked arithmetic, typed IDs and statuses, preconditions, explicit ownership, bounded collections,
  no Ada reserved words used as identifiers, conventional Ada naming, maximum source line length 120.
- GNATdoc leading comments for public specs; no undocumented public contracts or GNATdoc warnings.
- AUnit 26 in `tests/`; root test action really executes tests and propagates failure. Ada development
  tools in `tools/` using project_tools. At least 90% measured production line coverage and applicable
  GNATprove verification with explicit proof scope and justified exclusions. Never drop difficult
  production units from coverage simply to reach the threshold.
- Standard ada_quality discovery and measurement; quality_manager/improve integration through existing
  schemas and tools without linking quality tools in runtime. All release verification mandatory.
- All application-visible text (menus, accessible names, feedback, CLI help, errors) via messages/i18n
  and Guikit localization conventions. Source PDF text and metadata are not localized.
- Tasks and protected objects for background work. GUI/Vulkan ownership confined to event/render
  thread; no parsing, rendering, large hashes, file enumeration or persistence writes in UI callbacks.
- Linux first (including KDE Wayland/XWayland path where supported); Windows and macOS targets.
  Actual platform builds, live frame/input and accessibility checks required before claiming support.
- Proposed app license MIT OR Apache-2.0 WITH LLVM-exception, matching Books/Files/Guikit.
  pdflib retains MIT; bundled third-party fonts and data retain their own licenses and notices.
- No unsupported features disguised as fully implemented, no silent mocks or bypassed quality gates.

## 3. Evidence from current repositories

Inspected GitHub default branches, not merely the older design plans. These are source observations,
not a new build/test run. Record exact checked-out commit IDs and probe results during M0.

| Repository | Observation and consequence |
|---|---|
| [pdflib README](https://github.com/bracke/pdflib/blob/main/README.md), [API cheat sheet](https://github.com/bracke/pdflib/blob/main/docs/API_CHEATSHEET.md), [subset](https://github.com/bracke/pdflib/blob/main/docs/PDF_SUBSET.md) | Implemented native library: document open/repair/authentication, security info, display lists with image-resolution hint, tiles, thumbnails, text, search, selection, metadata, navigation, static annotations/forms and RGB ICC output profiles. Native JPX/JBIG2 and bitmap glyph support. Use these APIs; do not implement planned-but-renamed abstractions. |
| [pdflib roadmap](https://github.com/bracke/pdflib/blob/main/docs/ROADMAP.md) | Sixteen phases have implementation work; release remains blocked by platform qualification (B5), unpublished native dependencies/Alire name resolution (B7), and quality measurement (B8). Development can use tested sibling pins. Viewer release cannot conceal these blockers. |
| [Books architecture](https://github.com/bracke/books/blob/main/docs/ARCHITECTURE.md), [README](https://github.com/bracke/books/blob/main/README.md) | Existing document-tab app has Guikit/GLFW/Vulkan lifecycle, rendering, background worker, local state and localized command UI. Primary model for interaction and repository shape. |
| [Books storage](https://github.com/bracke/books/blob/main/docs/STORAGE.md) | Exclusive writer lock; settings.toml, SHA-256 keyed JSON, backup, recovery, immutable pending saves, revision checks, exports. Preserve these conventions, with PDF coordinate anchors. |
| [Books task record](https://github.com/bracke/books/blob/main/docs/TASK_STATUS.md), [release](https://github.com/bracke/books/blob/main/docs/RELEASE.md) | Headless tests, Linux staged installer, coverage, proof and machine-readable release report. Still open live input, rich accessibility, other platform and memory/worker qualifications. Use its infrastructure, not its unverified claims or limitations as an acceptance waiver. |
| [Files PDF thumbnail integration](https://github.com/bracke/files/blob/main/src/files-file_system-thumbnails-try_write_pdf_page.adb) | Actual calls Open_File, Set_Standard_Font_Directory, Display_Lists.Build, Rendering.Thumbnail and reads premultiplied RGBA. Use as working integration reference; unlike file-manager thumbnails, reader must surface incomplete rendering. |
| [Guikit Draw](https://github.com/bracke/guikit/blob/main/src/guikit-draw.ads), [Vulkan](https://github.com/bracke/guikit/blob/main/src/guikit-vulkan.ads) | Icon_Command supports shared pixels and aspect-correct explicit size; current backend is text/icon-atlas based, with limited clip contract. Do not assume it supports unrestricted full-screen page textures and arbitrary clipping. Probe and extend the general image-quad path in Guikit if needed. |
| [Books GPR](https://github.com/bracke/books/blob/main/books.gpr), [root manifest](https://github.com/bracke/books/blob/main/alire.toml), [test manifest](https://github.com/bracke/books/blob/main/tests/alire.toml), [tools manifest](https://github.com/bracke/books/blob/main/tools/alire.toml) | Verified exact compiler convention, separate app/test/tool roots, development profiles, AUnit, and release/tool layout. Preserve organization, remove EPUB-only dependencies. |

### 3.1 Books adaptation matrix

| Current Books code/pattern | PDF Viewer adaptation |
|---|---|
| Books_Main, Books.Desktop | Adapt command line, empty start, tabs, chooser, local paths/drop, window lifecycle, command routing, headless/live smoke. Split large desktop bodies and keep all costly jobs off UI thread. |
| Books.Settings, Books.Localization | Adapt schema, command registry, configurable Alt shortcuts, locale, theme, window geometry and recents. Replace typography, margins and CSS with PDF view/zoom/rotation options. |
| Books.Rendering.View and Draw | Reuse chrome, panel layout, focus, toolbars, page-mode presentation and Guikit semantic node conventions. Replace document glyph/layout pipeline with PDF tile/image layer. |
| Books.Media | Reuse Guikit.Shared_Bytes immutable image ownership pattern; PDF page pixels originate exclusively in pdflib, not Imagelib. |
| Books.Reader | Rework Session, history, commands, marks and view models; PDF has fixed page numbers/geometry, not spine occurrence, reflow offsets or EPUB layout. |
| Books.Jobs, reader task and persistence task | Adapt cancellation, request IDs, frozen snapshots, stale completion and shutdown model. Use Pdflib.Cancellation for PDF calls, shared context admission and multiple bounded jobs. Avoid current Books synchronous reset/IO paths. |
| Books.Files, Books.Storage | Reuse/adapt Hostkit private state directory, nonblocking writer lock, atomic write, backup, schema handling, save acknowledgements and exports. Adapt file identity to PDF source and mark anchors to canonical page coordinates. |
| Books.Chooser, command menu, tests and packaging | Adapt UI and tests, project_tools gates, fixture generation, installer/prefix behavior, catalogue bundle and report conventions. |
| Books.Containers, Books.XML, Books.Publications, Books.Documents, CSS/Styles, Layout, Search, Navigation | Do not port EPUB decoding, XHTML/CSS parsing, shaping/layout/repagination or independent PDF search/navigation engines. Delegate every corresponding PDF operation to pdflib. |

Inspect reusable generic functionality before copying. Use existing Guikit and Hostkit surfaces first.
If Books contains generic functionality clearly shared by the new app, prefer a small compatible extension
in the relevant existing library (with tests for both consumers), authorized separately if required.
Do not start a new reader framework, fork Guikit, or add pdflib format knowledge to a shared UI library.

## 4. Dependency ownership and readiness

| Dependency | Role / action |
|---|---|
| pdflib | Direct, sole PDF engine. Public interfaces only. Probe document/source consistency, repair/authentication, permissions, limits, render scale, navigation, search, selection, diagnostics, static annotations/forms, colour profiles. |
| guikit | Direct desktop widgets, drawing, events, palette, text fields, mirroring, accessibility session and Vulkan lifecycle. Probe dynamic image tiles, arbitrary rectangular clip, overlay composition, uploads and fence-safe retirement. |
| hostkit | Direct platform paths, settings directories, file metadata/identity, secure atomic storage, process writer lock, clipboard, file associations and user-confirmed URL opening. Reuse Books chooser where no native dialog abstraction exists. |
| messages, i18n | Direct when used by viewer catalogues, locale data, UI formatting; use Guikit's existing localization layer. pdflib owns Unicode search semantics. |
| a11y (repo a11ykit) | Accessibility through Guikit; direct dependency only for app calls to A11y. Extend reusable text/reading semantics if current node model cannot represent them. |
| tomllib, jsonlib | Existing configuration and per-document state serializers; validate bounded schemas before allocation and persistence. |
| cryptolib | Direct viewer use for streaming SHA-256 document identity, randomness for mark IDs and secure clearing where verified. pdflib uses it for native decryption; the viewer never implements PDF cryptography. |
| humanize | File size/metadata display through existing Guikit conventions (direct only if called). |
| textrender | Existing UI font rendering via Guikit; PDF glyphs are rendered by pdflib. No independent PDF text layout. |
| imagelib | Required transitively by pdflib for TIFF colour glyphs; direct app dependency only if needed for normal UI artwork. Not a second PDF image decoder. |
| zlib, jpeglib, textrender, imagelib, giflib, cryptolib | Native pdflib dependency closure. Keep all required sibling pins; JPEG 2000/JBIG2, TIFF glyphs and authentication depend on current versions. Never use community system C zlib. Audit Guikit/imagelib closure too. |
| df_vulkan, openglada_glfw | Existing Guikit graphics/platform stack; include direct GPR/manifest dependencies only when desktop bridge directly calls them, matching Books. |
| project_tools, AUnit, ada_quality | Development/test/release only, not application runtime. |

No archive/tarlib, EPUB parser, regexp, shaping, database, HTTP client, SSH or versionlib dependency
merely because those projects exist. Shaping may come transitively for UI text in future but is never
used to reshape PDF text.

### 4.1 Current pdflib dependency baseline

The newest `pdflib` manifest directly requires native zlib, jpeglib, textrender, imagelib and
cryptolib (plus giflib transitively through imagelib). Use all required compatible sibling pins.
The current [dependency audit](https://github.com/bracke/pdflib/blob/main/docs/DEPENDENCIES.md)
identifies jpeglib `a16e29b` (including earlier JPX/JBIG2, reduced decoding, exact work-memory and
dimension-limit fixes), textrender `e0626ae` (glyph support including JPEG/TIFF), imagelib `093a990`,
giflib `7dd7976`, cryptolib `def40e3` or later compatible (RC4 and existing AES/hash APIs), and
native zlib `b381bd8` as inspected bases. Verify the exact compatible revisions, including subsequent
fixes, by compilation and integration probes. These are not independently validated release versions.
Do not treat the repository's older release-report snapshot as evidence that the new main revision
has passed the whole quality gate. The latest commit separates coverage and development object/library
outputs; viewer checks must also isolate these outputs.

M0 must record version, actual Git commit and compatible manifest/GPR name for each dependency. Reuse
the existing sibling checkout layout, including root-level transitive pins in app, tests and tools as
required by Alire. Use `pdflib = "~0.1.0-dev"` initially only if verified with the actual manifest and
resolution. Preserve native zlib constraint and reject foreign PDF engine link artifacts. Release-stage
manifests must resolve approved native versions without development paths. Until the library and other
unpublished dependencies can resolve safely, deliver a development build only, not a public release.

## 5. Architecture

```text
PDF Viewer application
  Commands + sessions + settings + history + annotations + persistence
  Document adapter (public Pdflib interfaces)
       -> Pdflib.Documents + Pages + Navigation + Metadata + Annotations + Forms
       -> Pdflib.Display_Lists -> Rendering.Render / Render_Tile / Thumbnail
       -> Pdflib.Text + Selection + Search
  Viewport geometry + tile scheduling + immutable result/cache ownership
  Guikit draw + accessibility + shared bytes + Vulkan presentation
  Hostkit + messages/i18n + TOML/JSON + Crypto
  Separate AUnit and project_tools subcrates
```

Suggested application packages (refine to fit the actual Books organization):

| Ada package group | Responsibility |
|---|---|
| Pdf_Viewer.Types, .Limits, .Errors | Stable typed IDs, coordinates/checked numeric conversions, budgets, diagnostic mapping |
| .Documents, .Pdf_Adapter | Open/close public library handles, source consistency/fingerprint, initial profile/font setup, metadata/page/outline adapters |
| .Reader, .Sessions, .Commands | UI-independent session state, command registry, navigation history, validation |
| .Viewport, .Page_Layout, .Transforms | Fixed page layout and visible regions, fit/zoom/rotation, canonical/view coordinate conversion |
| .Jobs, .Snapshots, .Tile_Cache, .Rendering | Request/result ownership, cancellation, display-list reuse, tiles/thumbnails, pixel-to-Guikit adapter |
| .Search, .Selection, .Navigation | Orchestration over pdflib results, UI navigation, cross-page selection assembly; no duplicate text engine |
| .Marks, .Settings, .Storage, .Exports | Local bookmarks/highlights/notes, persistence and explicit export |
| .Desktop, .UI, .UI.Reader, .UI.Panels, .Chooser | Window, Guikit commands and UI events; split focused child packages |
| .Localization, .Accessibility | Catalogues and semantic reader actions |

Do not import Guikit/Vulkan from the document or command core. Compile a headless document/geometry/model
test target without window initialization. Keep a single owner of each limited controlled library
object; transfer ownership through explicit handles/leases, never via accidental Ada copying.

### 5.1 Actual pdflib operations

The current public API is the contract. Verify exact signatures as part of M0.

| Operation | Existing interface / app responsibility |
|---|---|
| Shared limits | Pdflib.Contexts.Create, Limits.Default_Profile/Validate; one shared context across active document sessions. |
| Open and close | Documents.Open_File (shared context), Open_Memory (owned copy), `Password`, `Repair`, `Was_Repaired`, Close and Open_Diagnostics. Set trusted Standard_Font_Directory before any build/text search. |
| Page geometry | Pages.Count/Get/Pixel_Size; preserve CropBox, intrinsic Rotate and UserUnit. |
| List building | Display_Lists.Build with explicit Strict/Best_Effort, View intent, annotation inclusion, Image_Resolution, diagnostics and cancellation. Key reduced lists by intended image resolution; reuse full-quality lists across zoom. No list accepted if invalid. |
| Rendering | Rendering.Page_Transform, Page_Region, Render, Render_Tile, Render_Into, Thumbnail, Thumbnail_Resolution; surfaces report Width/Height/Stride/Format/Area/Bytes. Surface.Bytes makes a copy, so account both buffers. |
| Security | Pdflib.Security.Info: encrypted, revision, owner access, cipher, permissions and accessibility extraction. Library reports permissions; viewer implements its explicit access policy. |
| Output colour | Pdflib.Colour_Profiles.Load and Render_Options.Output (No_Profile by default). Load caller-approved RGB ICC profiles only in a qualified display pipeline. |
| Text | Text.Extract, UTF_8, Cluster, cluster coordinates and flags. Reuse extraction options consistently. |
| Selection | Selection.Hit_Test (canonical point, distance), Range_Text, Range_Quads, Bounds; caret positions are 1-based and ranges are widened to whole mapped groups. |
| Search | Search.Find on document page ranges or list, Search_Options, Match_Count/Get/Matched_Text/Quad, Truncated/Next/Is_Complete. Query lengths and batches bounded; use exact continuation. |
| Navigation | Navigation.Get_Outline, Get_Links, Get_Page_Label, Find_Destination and Get_Features; target fit modes, optional coordinates, To_Canonical/Point/Box, link quads. Only valid internal targets become navigation commands. |
| Metadata and static features | Metadata.Get_Info, Annotations.Get_Annotations, Forms.Get_Fields. Display inert text; no action executor. |
| Cancellation | One aliased Pdflib.Cancellation.Token per live request, Request called by controller; keep token alive until caller returns. Never reset/reuse a cancelled token. |

URW base35 standard font substitutions are essential; use the caller-approved installed resource
directory with the fourteen expected fonts, separately distributed under AGPL-3.0 with font exception.
Do not search document-provided paths or silently omit font data. Package all notices required by
pdflib, Adobe/Unicode data and dependencies. Missing asset yields visible diagnostic and fails release
smoke. Strict rendering by default; an explicit best-effort view on failure remains visibly marked
incomplete across all view modes and thumbnails. Warning flags (e.g. substituted fonts, unmapped text,
approximate colour, ignored active content) have distinct meaning and severity.

### 5.2 Session and source identity

- Session_ID remains unique for app lifetime; Document_Generation increases on reopen/change; separate
  View_Generation, Search_Generation, render configuration generation and state Revision.
- Session owns the limited Document handle, source token, page descriptor table, fixed page-position
  index, selected page/anchor, view preset, history, marks and pending requests.
- Open in staged candidate session. Successful parse plus known page count makes tab usable; a page
  may still fail. Failed open does not replace a previously valid session. Same resolved path activates
  existing tab; different paths with equal verified bytes may share state, but not view state.
- Source path is canonicalized only from user input. Accept ordinary local files and reject special
  or blocking sources. Test Hostkit regular-file checks and pdflib's actual opened-source behavior.
- Identity is lowercase SHA-256 of exact source bytes. Stream in bounded chunks from the same
  opened source used by the document (or immutable owned bytes); check file identity/size/change
  token around fingerprint and operations. Do not hash a path separately and assume it is the opened
  document. If public pdflib source access/checking is insufficient, add an upstream caller-facing
  source consistency/fingerprint facility with tests, not PDF-specific handle internals in app.
- A read-only descriptor alone does not freeze in-place writes. Detect replacement/change and
  invalidate all jobs, display lists, search ranges, fingerprints and pending persistence; request
  explicit reopen. Do not claim hostile concurrent-write snapshot guarantees unless actually provided.
  If immutable version identity cannot be guaranteed, disable automatic mark/state association until
  verified. Use bounded in-memory source for smaller files if this resolves the contract with explicit
  budget accounting; do not create durable PDF copies.
- Document.Close is forbidden while queries are in flight. Mark closing, stop admission, request
  cancellation, collect workers, release resources, then close. Destroyed tab IDs are never reused;
  detached immutable Display_List instances can outlive closed documents per pdflib, but the viewer
  retires their cache entries and accounts them until actually freed.

### 5.3 Authentication, permissions and structural repair

The standard PDF security handler is implemented in pdflib (D24). The viewer uses its password API
rather than inventing encryption support. On initial open, attempt an empty password, then handle
`Password_Required` through a masked, localized prompt on the relevant candidate tab. Retry on
a worker with a fresh document/token, bounded input length consistent with pdflib's accepted UTF-8,
cancel/close support and an incorrect-password message based on safe diagnostics.
`Encrypted_Document` means an unsupported security handler, not a prompt that can be solved by
repeated password retries. Report malformed encryption separately from missing/incorrect passwords.

Do not put passwords in arguments, environment variables, command history, settings, recent-file
entries, logs, telemetry, exception text or persistence jobs. Disable clipboard copy from password
fields and accessible disclosure of password contents. Keep only the bounded transient buffer
needed for a request; minimize Ada string copies, clear the widget and worker buffer on completion,
failure, cancel and shutdown, and use existing verified secure-clear facilities. Do not promise
system-wide secret erasure from RAM, paging or crash dumps. pdflib owns the file key and decryption.

After successful open, query `Pdflib.Security.Info`. For encrypted documents opened with user access,
enforce the reported Copy permission on clipboard, document-text export, externally exposed
selection text and saved document quotes; accessibility exposure uses the separate
Extract_For_Accessibility permission. Authorized owner access and unencrypted documents allow those
features. Search remains an on-screen reading aid; when copying is denied, use page references and
in-view highlights, no exportable snippets. Centralize the command gates, including headless and
accessibility paths; no alternative copy route. If policy data is inconsistent, surface a warning
and apply the more restrictive applicable permission until explicitly resolved. These are application
policy choices, not a claim that /P cryptographically prevents extraction by other software.
Local reading position, geometry-only bookmarks and user-authored notes do not edit the PDF; they
remain allowed. Neither user nor owner access enables PDF editing, form submission or other
out-of-scope operations; printing follows the document's print permission (user decision 2026-12-26).

For encrypted documents retain no decrypted page rasters, full extracted text, annotation/form
contents, metadata snippets, or document quotes in persistent storage by default, even with owner
access. Persist digest of the original encrypted bytes, geometry and user-authored notes, not the
password or decrypted bytes. Allow an authorized, explicit export of permitted selected content
with a clear plaintext destination warning; re-opening requires authentication before state restore.
All transient text/pixel/list/cache lifetimes are bound to authenticated tab/session leases.

Structural repair (D28) is distinct from rendering best effort. Ordinary opening explicitly uses
`Repair => True`, the current library default; strict-validation mode uses `Repair => False`.
Display `Was_Repaired` and structured `pdf.repair.*` warnings, including later lazy stream repairs in
build/render/extraction results. Distinguish repaired-but-fully-rendered output from incomplete
rendering. Do not clear the warning when changing pages.
For rebuilt page trees, show page ordering as recovered, not necessarily original. The repair
implementation is entirely pdflib's bounded structural recovery; do not add fallback parsing,
unbounded scanning, repeated retries on limits or auto-repair for unsupported/security failures.
If repair mode is changed, reopen into a new document generation. Do not silently restore marks
from a different recovered page mapping: persist repair mode and page-mapping/version basis and
resolve existing anchors conservatively.

## 6. Viewer geometry and rendering contract

PDF fixed-layout pages are not reflowed. Canonical coordinates supplied by pdflib are cropped,
intrinsically rotated physical points, origin lower left. Page_Transform converts to upper-left device
pixels (s = DPI / 72); apply user rotation exactly once on top of intrinsic rotation. For PDF rotation,
crop, negative original origins or UserUnit never derive independent PDF-space transforms.

Represent visual page placement, scroll offsets and framebuffer scale separately from device pixel
transform. Use one canonical -> page-device -> viewport -> framebuffer mapping for drawing, search,
selection, annotation overlays, hit testing, internal destinations and accessibility boxes. Implement
validated inverse conversion. Test corner mappings and round trips for each rotation and fractional DPI.

- Zoom 100% convention: 1 physical PDF point = 96/72 logical UI pixels; framebuffer DPI = logical
  pixels per point * device scale * 72. This is a defined viewing convention, not a promise of measured
  real-world size on uncalibrated monitors. Fit modes use current viewport and rotated page dimensions.
- Zoom bounds initial 10%–800%, subject to valid representable transforms and library limits. If no
  valid tile can be produced, report a limit rather than silently change scale. Pointer-centered zoom
  retains canonical point; fit modes/resize preserve anchor and relative vertical viewport location.
- Continuous mode uses prefix offsets/indexed page positions and visible-range lookup, not widgets
  for every page. With mixed sizes, use per-page actual sizes and centering. Use checked 64-bit/validated
  floating geometry for long scroll ranges; scrollbar position does not lose current page precision.
- Page anchor: physical page index + canonical point + viewport-relative fraction; serialize
  independently of device scale and layout mode. Page labels may be duplicate/non-numeric; distinguish
  them from indexes. Preserve anchor through zoom, rotation, view switch, DPI and sidebar resize.
- Tile grid begins at fixed full-page device origin, initially 512 x 512 pixels, with edge intersection.
  Identical full-page transform, background, AA and sampling grid for all tiles. No seams, per-tile
  transform rounding, unbounded full-page allocation or hidden image resampling. Use Render_Tile for
  large zoom; thumbnails and small/single pages may use Thumbnail or Render.
- Display-list cache key = source/document generation, page, content/font generation, build mode,
  intent, annotation inclusion, intended image resolution (D26). Full-quality lists (`Image_Resolution => 0.0`) remain reusable at every zoom; for fitted page and thumbnail builds use the appropriate
  positive pixels-per-canonical-point value (`Rendering.Thumbnail_Resolution` for thumbnails),
  promoting/rebuilding a reduced JPX list when zoom requires higher resolution. A reduced list is
  never promoted to a full-quality list by changing only its render DPI. Do not repeatedly rebuild
  on small pans or resolution changes within a qualified cache bucket. Masked JPX and other codecs
  keep their library-defined full decoding behavior.
- Tile key = display-list content and resolution identity, physical page, user rotation, exact
  framebuffer render scale/transform, tile rectangle, background, AA and output-profile identity
  and intent. Canonical overlay state excluded. Reuse matching cached tiles on pan/tab switch;
  never display reduced-resolution or mismatched-transform pixels as definitive high-quality output.
- On zoom/resize, old tiles may temporarily be drawn as explicitly stale previews aligned using old
  transform and clipped correctly; exact new results atomically replace them. Disable geometry
  interactions against mismatched views. Missing tile shows loading or actual failure, not white
  successful page. Strict/best-effort and approximation indicators are attached to current page/list.
- Convert opaque white RGBA8 premultiplied surface to verified Guikit format without alpha double
  multiplication, stride errors, channel swap, upside-down or copies of unbounded buffers.
- Use generic image quads, explicit destination and clip rectangles, shared immutable buffers and
  stable texture identity. Probe existing icon path for thumbnails; for reader tiles, require
  viewport clipping in all directions, non-square quads, multiple image sizes, no atlas overflow,
  upload reuse and safe GPU lifetime. If it cannot meet these, implement general Guikit image
  commands with bounded per-texture cache/staging/fence retirement and tested clipping/z-order in
  Guikit. Maintain compatibility with Files/Books icons and text. Do not create a PDF-specific Vulkan
  renderer or route each page to disk/PPM.
- Document page colors remain faithful in light/dark/high-contrast chrome. Use pdflib's default
  sRGB output; it already applies supported input ICC profiles and intents (D17/D22). Keep optional
  caller-selected ICC output profile support (D23) behind a verified Guikit/OS colour pipeline;
  use `Colour_Profiles.Load` with bounded bytes (16 MiB profile limit), account its approximately
  430 KiB shared lookup table outside library context, detect output profile changes in cache keys,
  and avoid double colour conversion. Do not claim automatic monitor-profile management. Never
  load a profile path from PDF content. Optional inversion is not a V1 commitment.
- Existing annotations and AcroForm values use pdflib normal appearances or its documented simple
  generated fallback (D18/D21), never a second drawing implementation. Expose read-only metadata
  distinctly from local reading marks, no activation of widgets/attachments. NoZoom and NoRotate
  are handled by pdflib (D25) for intrinsic page rotation and render magnification; extraction/hit
  testing uses 72-dpi appearance coordinates. Verify user rotation and HiDPI presentation: do not
  reapply the flags or blindly transform fixed-size annotation hit regions as regular page text.
  Use `Annotations.Get_Annotations` flags/rects to identify differences; suppress unsafe highlight/
  click mapping for affected appearance text until tested device-aware geometry is available. If
  needed extend pdflib's consumer-facing geometry API rather than duplicate its appearance engine.
- Overlay search/selection/local marks separate from pixel cache; draw oriented quads without
  converting them all into misleading axis-aligned bounding rectangles.

## 7. Tasks, limits and failure handling

Initial policy values are proposals to validate/tune in M2 and M9, not claims about existing APIs.

| Budget | Initial maximum / policy |
|---|---|
| Document input / pages | pdflib default profile ceilings (currently planned 1 GiB / 50,000 pages); confirm actual profile |
| Library live memory | One shared context, current pdflib defaults 1.5 GiB Total_Live_Bytes and 1 GiB Operation_Work_Bytes (D27). These ceilings, not reservations, accommodate large JPX images. |
| Library operations / workers | At most 4 concurrent library operations under validated context; viewer initially 3 workers so visible render work cannot be starved by background search/metadata |
| Tabs | 32; admission and user feedback on exceeding |
| Queued jobs / results | 64 queued, 16 ready results, plus strict byte budgets; cancel/coalesce obsolete requests |
| CPU tile bytes / GPU textures | Initial 128 MiB / 128 MiB independent ceilings across all tabs; count actual stride, staging and retained/in-flight allocations |
| Thumbnails / extracted text / app metadata | Separate 32 / 64 / 64 MiB budgets; account copies, vectors and snapshots, not only logical counts |
| Aggregate app-owned cache/staging bytes | 384 MiB overall ceiling including the independent app budgets above, output-profile memory and staging; individual maxima are not simultaneously guaranteed. |
| Search | 100 results per UI batch, cap retained matches/snippets to 1,000 or bytes limit, expose continuation; query <= verified Search.Max_Query_Length |
| Recents / history / marks | 20 paths, 128 history entries per tab, 256 marks per digest initially |
| State | 4 MiB JSON/document, note 4 KiB, quote 512 bytes, bounded settings and total private state storage |

Avoid double-counting ownership in reports but never omit copied/staging/GPU buffers. App ceilings do
not override pdflib's resource limits. Adopt current defaults rather than the obsolete 768 MiB/256 MiB
limits. For constrained hosts validate a lower profile explicitly; explain that large JPX pages may then
exceed it and do not silently reduce final rendering fidelity. Large parallel decode jobs contend for
the context budget even when operation slots are free; schedule fairly and avoid repeated immediate
retries. Use reduced JPX decoding for suitable viewport/thumbnail scales to avoid needless work. Reserve before allocation; release only when CPU owner and
in-flight GPU use are finished. Use bounded LRU eviction across closed/background/visible priorities,
pinned tiles cannot be evicted until safe. On pressure, evict unpinned thumbnails/old tiles and reduce
prefetch, not correctness or security. If context admission returns limit, schedule at app boundary
instead of busy retrying. Record resource-limit diagnostics and retain usable other tabs.

Tasks:
1. GUI/controller owns mutable session/UI command state.
2. Bounded worker pool calls pdflib on document/list leases; active visible page first, visible tiles,
   next/previous viewport prefetch, metadata/thumbnails/search with fair scheduling. Search in bounded
   page ranges to provide progress and permit cancellation. Keep one worker slot available or
   preempt background jobs when foreground work is queued.
3. Results are immutable owning records with full generation IDs and statuses; controller validates
   before accepting. A stale completion is finalized and releases reservation even when cancelled.
4. Dedicated storage worker serializes immutable revisions, acknowledges exact revision.
5. On shutdown, stop admission, cancel jobs, drain results asynchronously, finish/retry/discard pending
   storage with explicit user choice, join workers, then release document handles, GPU resources and
   host sessions. Handle worker exceptions as visible internal failure, not a successful blank page.
   Cooperative cancellation is not a hard real-time guarantee; UI remains responsive while closing.

## 8. GUI interaction, text, accessibility and persistence

### 8.1 Books-style desktop

Top menu/command palette, toolbar (open, back/forward, previous/next, page field/count, zoom, fit,
rotation, find, sidebar, fullscreen), tab strip, central scrollable page canvas, collapsible resizable
sidebar and status bar. Left sidebar sections: thumbnails, outline, local marks, existing annotations
and find results. Document information dialog shows filename, size, format, page count, metadata and
safe capabilities/warnings; no false signature trust indicator. No redundant chrome or promotional
start screen. Startup matches Books: Open and recent paths, no catalogue.

All controls use common command registry and enablement rules based on active session, focus, selection
and loading/error state. Maintain stable focus across worker results, modal confirmation and tab changes.
Default keyboard controls based on Books: Ctrl+O/W/Q, Ctrl+Tab, Ctrl+F/C, F3/Shift+F3, Ctrl+G, Alt+Left/Right,
arrows/PageUp/PageDown/Space at reader focus, Home/End, Ctrl+Plus/Minus/0, fullscreen F11, Esc.
Fit width/page, rotate left/right, sidebar, bookmark, notes, exports and mode switch also discoverable
through command menu. Configurable shortcuts with conflict detection; standard text fields retain
normal editing/navigation. Use platform modifier conventions. Mirror UI for RTL locale, never mirror
PDF page pixels or intrinsic coordinate geometry.

### 8.2 Search, selection and navigation

- Use Text.Extract on compiled list; select via Selection.Hit_Test with bounded distance, no hit
  on blank margins. Keep text order and extraction options consistent across all jobs; disclose
  heuristic reading order and incomplete mapping. Selection Range_Text and Range_Quads use caret
  positions, not byte offsets. Copy via Hostkit/Guikit clipboard after explicit command.
- Cross-page selection is app orchestration: first partial page, each intermediate full page, final
  partial page; canonical page ordering, explicit page break separator, bounded clipboard size.
  Do not combine disconnected page text as one pdflib page range. Mouse, keyboard and accessibility
  selection share domain commands; edge scrolling/cancel and focus transitions are tested.
- Search options map directly onto Search_Options (default case-insensitive/NFC/whitespace normalized
  in viewer; literal option available; whole-word and include existing invisible OCR text configurable).
  Do not implement independent normalization. Results maintain page index, text range, canonical
  quads and exact search continuation + completion status. New query cancels old query; search empty
  clears UI, not an error dialog. Distinguish no matches after complete scan, partial text/search,
  more results available and cancelled. Next/previous can request more ranges and wraps only after
  complete range established; indicate wrap. Report page-level failures, and explicitly track pages
  skipped if the app chooses to continue past them.
- Use navigation public target descriptors and honor valid destination types where available;
  otherwise navigate to page and label unsupported fit/offset explicitly. No guessed raw PDF object
  parsing. One history entry for deliberate page/link/mark/search jump, not every scroll event.
  Broken destinations nonfatal. Validate page index and canonical geometry.

### 8.3 Accessibility/localization

Publish Guikit controls, tabs, lists, dialog, document and status nodes. Provide accessible page
announcement, reading text in extraction order, selected text, links, search/mark list and actions.
Do not expose a page solely as an image. An image-only page has honest image/no-text description,
not invented OCR. Generic Guikit/A11y text range/role extensions may be required: probe live AT-SPI,
UI Automation, NSAccessibility and track missing features as blockers for platform claims.
Keyboard-only workflows open/read/search/select/mark/export/settings; focus returns from dialogs.
Localize all app-visible messages, catalogues initially English/German following Books, Danish
catalogue and RTL locale fallback checks recommended/included in initial catalogue work. Do not alter
PDF document Unicode; sanitize control/bidi display in filenames, metadata, URLs and logs.
User decision 2026-12-28: the viewer supports every language Files translates in full, so the catalogue
holds English, German, Danish, French, Spanish, Swedish, Norwegian (Bokmål), Dutch, Italian, Portuguese,
Finnish, Arabic, Hebrew, Persian, Urdu and Yiddish, each with every key. Arabic gets its own texts in
place of the earlier English fallback; Arabic, Hebrew, Persian, Urdu and Yiddish lay out right to left.
Interface text uses the host's preferred monospaced font, found as Files finds its own, else the bundled DejaVu
Sans Mono, and loads the system's Guikit fallback faces after it.

### 8.4 Storage, marks and exports

Use Books-style private Hostkit config directory for viewer-specific state. No shared or coupled
Books state files. TOML schema 1: window dimensions, theme/language, shortcut bindings, view defaults,
bounded recent paths. JSON schema 1 keyed by verified digest: fingerprint, schema, per-document
physical page and canonical anchor, zoom/mode/rotation, marks and bounded local preferences.
Keep no copied PDFs, full text indexes, raster caches or decoded fonts on disk. Follow §5.3 for
protected documents: no passwords, decrypted content or extracted quotes in automatically saved state;
record repair/profile basis for geometry anchors without storing cryptographic secrets.

Marks contain stable ID, created/modified timestamps, kind (bookmark/highlight/note), page index,
canonical point or oriented quads, optional text-order extraction profile/caret interval, bounded
quote/note, color. Quote/context used only for unambiguous recovery within identical digest if
extraction algorithm changes; if unresolved, preserve mark visibly and do not silently relocate.
Store geometry in canonical physical points, never view/device coords; cross-page marks contain
bounded per-page segments. Existing document annotations are read-only and
kept distinct from local marks.

Single nonblocking writer lock; second instance read-only state mode if lock unavailable. Frozen save
snapshots with revision acknowledgements; debounce position about 1 second, marks promptly. Same
digest tabs share a synchronized persistence owner; marks committed serially, last deliberately
active tab's committed position wins. Clear/remove recents, reset marks and delete per-document state
only through separate explicit commands and confirmation.

Validate JSON/TOML size/types/schema; use same-directory private temp, flush/sync, atomic replace and
directory sync as host supports; keep last-known-good backup. Recover with notice; unknown future
schema disables writes, never destructively overwrites. Handle disk full/permissions/interrupted
replace and lock contention. Do not report saved until exact revision acknowledged; close/quit
offers retry, discard or cancel if unsaved. Privacy: private files, bounded retained entries; explicit
delete also removes applicable backup, but cannot promise deletion of exports or OS snapshots.

Export only user-selected JSON or Markdown local mark file, with metadata, page indices/labels,
note, quote, geometry and schema. Validate destination is not source PDF or app state alias; confirm
overwrite and write atomically. Treat notes/document text as inert escaped content. Headless checks
do not modify user settings, use isolated temporary state.

## 9. Implementation milestones

Every milestone delivers actual implementation, AUnit tests, user/agent documentation, acceptance
evidence and blocker updates in docs/TASK_STATUS.md. IDs below are mandatory tests/checks, not task
estimates. Each phase ends with development check_all; unsupported claims are never accepted.
Upstream fixes go to the owning repository and are tested there before viewer acceptance.

### M0 — Establish real dependency and Books baseline
- M0.1: Clone or inspect current local Books, pdflib, Guikit, Files, Hostkit, a11ykit, messages,
  i18n, cryptolib, JSON/TOML and project_tools. Record exact commits and owner/API table. Inspect
  Books desktop, reader, rendering, jobs, files, storage, settings, chooser, tests and tools.
- M0.2: Create standard app/test/tools Alire roots, GPR, README/AGENTS/LICENSE and task record.
  Implement root test action, compiler pin, validation profile, stub-free empty desktop and
  catalogue/command smoke. No new runtime library. Build dependency closure with native pins.
- M0.3: Build a public-API-only PDF probe: open plain and standard-encrypted fixtures with correct,
  empty and invalid passwords, security permissions, repaired and strict open, set fonts, count/get
  page, build strict/full and reduced image-resolution lists, render/thumbnail/tile (JPX/JBIG2),
  extract/search/selection, outline/link/form data and fallback appearances, cancellation and close.
  Probe caller RGB output-profile API and NoZoom/NoRotate geometry separately.
  Dynamic image capability probe and source-identity probe; specify any upstream changes explicitly.
- Acceptance: A00-01 all three roots build, deliberate failing AUnit test propagates (remove seed);
  A00-02 probe authenticates, repairs, renders/decodes pixels and text from actual pdflib; A00-03 dependency link audit
  rejects system C zlib and foreign engines; A00-04 all evidence/gaps recorded; A00-05 pixel
  clipping/upload and stable opened-source probe pass or block dependent tasks.

### M1 — Shared dependency readiness and image presentation
- Add only required Hostkit/pdflib source identity, Guikit image and accessibility capabilities
  identified in probes. Preserve Books and Files consumers. Generic image-quads use bounded shared
  bytes, full clips, stable upload identity, fence-aware freeing and correct alpha.
- Acceptance: A01-01 arbitrary non-square RGBA quad and four-edge clip; A01-02 multiple adjacent
  tiles at HiDPI, expected pixel fixtures, no stretching/seams; A01-03 reuse/removal/device
  recreation and exhausted texture-budget tests; A01-04 all upstream checks plus Books/Files
  image regressions; A01-05 source replacement and in-place mutation tests, explicit identity policy.

### M2 — Document session, commands, jobs and limits
- Implement typed IDs, session candidate/open/close, shared Pdflib.Contexts, current D27 limits,
  resource leases, bounded worker pool and result queues, safe cancellation, generation validation,
  command registry and shutdown. Hash from verified source and keep caller supplied font root.
  Implement password prompt state, permission gates, repair mode and diagnostics per §5.3.
- Acceptance: A02-01 valid, empty, missing, special-file opens; encryption R2–R6 correct/empty/incorrect password,
  unknown handler rejection, cancelled prompt and no password retention; repairable and irreparable
  documents (strict vs repair), positive and negative permission command tests;
  A02-02 independent multi-tab open/close/reopen, stale results and failed reopen;
  A02-03 concurrent capped operations, queue/memory exhaustion, cancellation during rendering;
  A02-04 close/quit while active joins workers, no invalid handle or resource leaks;
  A02-05 no source reads controlled by documents, source change invalidates sessions.

### M3 — Page model, transforms and rendering
- Implement canonical/page/device/view transforms, offset index, fit/zoom/rotation, display-list
  LRU with image-resolution-aware identity, tile keys, CPU/GPU caches, preview handling, renderer
  diagnostics and thumbnail job primitives. Use current codecs and sRGB default; qualify optional
  output-profile rendering and fixed-size annotation geometry before exposing related behaviors.
- Acceptance: A03-01 0/90/180/270 intrinsic + view rotation, mixed MediaBox/CropBox/UserUnit;
  A03-02 coordinate round trips and exact pointer zoom anchor at fractional scale;
  A03-03 full vs reassembled tile image equivalence, clipping and overlay correspondence;
  A03-04 huge pages and 50,000-page descriptor stress bounded, visible work prioritized;
  A03-05 strict failure/incomplete flags never appear as complete page; missing fonts surfaced;
  A03-06 JPX thumbnail reduction, full-quality zoom promotion, masked JPX, JBIG2 scan and large
  decoder admission/eviction; A03-07 NoZoom/NoRotate, user rotation, annotation hit mapping and
  output profile/cache identity tests (if exposed).

### M4 — Books-style desktop reading experience
- Adapt Books window/input/command/chooser/menus/tabs, localized start and status, page view
  (single/spread/continuous), scroll/pan, fit/zoom, rotation, fullscreen and focus mode.
  Use only command model for input, not duplicated button handlers. Main thread does no slow IO.
- Acceptance: A04-01 headless frame for empty/valid/failed opens contains expected content;
  A04-02 live rendered nonblank page, correct input/resize/HiDPI and clean teardown;
  A04-03 mixed spread, cover and odd last page, virtual continuous scroll and huge-page pan;
  A04-04 drag/drop/multiple arguments/file chooser/tab keyboard workflows, focus and commands,
  masked password dialog and repair/permission status accessible and localized;
  A04-05 rapid zoom/resize/navigation never commits stale pixels or changes wrong tab.

### M5 — Navigation, diagnostic and information panels
- Page entry and labels, sidebar thumbnails/outline, valid internal destinations, previous/next
  history; read-only metadata, annotation/form data; external link confirmation if qualified.
  Handle missing or malformed outline/link and dynamic thumbnail status.
- Acceptance: A05-01 outline order/nesting, direct/named destinations, duplicate labels;
  A05-02 canonical jump and history restore after zoom/rotation; thumbnails virtualized;
  A05-03 invalid links, blocked schemes, document auto-action fixtures, explicit confirmed URL only;
  A05-04 generated annotation/widget appearances and stored appearances remain inert, no attachment
  extraction/submit/action; password-field values withheld; page/open repair warnings localized;
  read-only security information shown and valid permission states reflected in commands.

### M6 — Search, selection and clipboard
- Integrate public Unicode extraction and hit testing, caret ranges, cross-page assembly,
  search options/continuation, bounded snippets, progress/cancellation and oriented highlight overlay.
- Acceptance: A06-01 composed/decomposed accents, case-fold expansion, ligatures, RTL,
  vertical/rotated text and line whitespace mapping; A06-02 exact geometry matches at zoom,
  crop/rotations; A06-03 selection copy across pages and explicit limit; image-only/hidden text;
  A06-04 rapid query changes/cancel, continuation, partial vs complete/no matches, no duplicate
  results or false wraps; A06-05 live clipboard/keyboard/pointer and focus tests; A06-06 denied-copy user session cannot
  copy/export text or snippets by any route, accessible extraction independently gated, owner and
  unencrypted sessions retain permitted functionality; fixed-size annotation text mapping honest.

### M7 — Bookmarks, reading state, local annotations and export
- Adapt Books persistence pattern, TOML/JSON, digest-based state, atomic writes/backup,
  private lock, mark CRUD and export, close/shutdown handling and isolated smoke state.
- Acceptance: A07-01 exact unchanged bytes restore anchor and marks after copy/rename; changed
  bytes do not inherit marks; A07-02 rotated/zoomed mode preserves mark position and selection;
  A07-03 malformed/future schema, lock conflict, interrupted write/disk full/permissions, backup;
  A07-04 concurrent tabs and stale acknowledgement, retry/discard/cancel, reset vs source deletion;
  A07-05 JSON parsed export and Markdown escaping, overwrite validation, original PDF hash unchanged;
  A07-06 protected-file state contains no secrets or automatically persisted decrypted data, authorized
  export only, repair-generation marks never silently mapped to a different page.

### M8 — Localization, accessibility and workflow polish
- Complete localized catalogues, error/quality UI, accessible tree, text/selection/link/list
  actions, keyboard-only flows, shortcut validation, themes/RTL UI and high contrast.
  Reuse Guikit Accessibility.Session and actual A11y requests.
- Acceptance: A08-01 key/placeholder completeness in every catalogue language (user decision 2026-12-28);
  A08-02 all core workflows keyboard-only, focus restoration, screen reader tree and actions;
  A08-03 live accessibility checks on each claimed platform; missing bridge is explicit blocker;
  A08-04 no mirrored page in RTL UI; readable warning/loading, focus and no-text states.

### M9 — Adversarial, corpus and resource hardening
- Use hand-authored/generated Ada fixtures and licensed/public-domain PDFs (record exact
  provenance/hash/license). Static drawing, text, CMaps/fonts, transparency, scanned pages,
  malformed/unsupported, repairable and truncated streams/xrefs, encrypted fixtures, permission gates,
  large JPX/JBIG2 and font scans, annotation fallbacks, external-reference/active features, huge
  input/zoom and concurrency.
- Verify native dependency closure, memory and work budget, no unauthorized writes/network/process
  activation, mutation/fingerprint behavior, task shutdown, resource release and private diagnostics.
- Acceptance: A09-01 page/tile pixel golden and semantic extraction/copy/navigation fixtures;
  A09-02 malformed/hostile and limit tests no hang/unbounded allocation or crashes;
  A09-03 multi-hour open/close/zoom/search stress, after warmup resource usage bounded and no
  stale document/texture/worker entries; A09-04 source hashes unchanged except by the user's own save into the
  PDF, no document-controlled actions/IO, no persisted passwords or decrypted content; A09-05 >=90% measured line coverage, applicable proof and GNATdoc checks.

### M10 — Distribution and quality-system integration
- Adapt Books tools/package_release, prefix installer, icon/localization assets, MIME application/pdf
  association and platform file-open integration; ship trusted URW base35 and all data notices.
  Do not force default viewer registration. Linux development and validated install first;
  Windows/macOS build/real-window/input/accessibility/package checks as targets.
- Use actual project_tools, schema/evidence conventions and quality_manager/improve/ada_quality
  discovery; fix upstream B5/B7/B8 or explicitly record them as release blockers, not skips.
- Acceptance: A10-01 root/test/tools clean and release profile builds with approved pins;
  A10-02 mandatory check_all, coverage, proof, GNATdoc, dependency notices/closure and quality
  report pass; A10-03 isolated install/start/open/asset lookup/uninstall, no dev paths;
  A10-04 true live tests including open association, input and accessibility per platform;
  A10-05 release report rejects missing/skipped/failed mandatory gates and native dependency
  absence; no claim of release readiness before all pass.

## 10. Repository shape and commands

```text
pdf_viewer/
  alire.toml
  pdf_viewer.gpr
  AGENTS.md
  README.md
  LICENSE
  CHANGELOG.md
  src/                         # Pdf_Viewer.* and pdf_viewer_main.adb
  tests/
    alire.toml
    pdf_viewer_tests.gpr
    src/
    fixtures/                  # source, generation and license manifest
  tools/
    alire.toml
    pdf_viewer_tools.gpr
    src/                       # check_all, check_coverage, release_check,
                               # release_report, make_fixture, probe_pdf,
                               # package_release, pdf_viewer_setup
  share/
    catalogs/
    icons/
    applications/
    fonts/                     # approved pdflib URW base35 resources and notices
  packaging/
    linux/
    windows/
    macos/
  docs/
    IMPLEMENTATION_PLAN.md
    ARCHITECTURE.md
    DEPENDENCIES.md
    PDF_SUPPORT.md             # reference actual pdflib subset + viewer-specific limits
    STATE_FORMAT.md
    SECURITY.md
    TESTING.md
    RELEASE.md
    TASK_STATUS.md
    API_CHEATSHEET.md
    AI_GUIDE.md
```

Follow actual Books build and package conventions; do not invent a separate framework. Illustrative
commands to implement and verify (developer commands, not committed shell scripts):

```text
alr exec -- gnatls --version
alr build
alr test
alr --chdir tests test
alr --chdir tools build
tools/bin/check_all
tools/bin/check_coverage
tools/bin/release_check
tools/bin/release_report --validate --check
bin/pdf_viewer --help
bin/pdf_viewer --version
bin/pdf_viewer --headless-smoke
bin/pdf_viewer --headless-gui tests/fixtures/basic.pdf
bin/pdf_viewer --live-smoke tests/fixtures/basic.pdf
bin/pdf_viewer --check tests/fixtures/basic.pdf
```

--check validates strict structural open (`Repair => False`) and reported scope for each file; an
explicitly requested repair/open mode can report recovered structure, and a render-validation mode
can check pages under bounds. Passwords are never accepted as command-line options; an encrypted
headless fixture may use an intentionally empty user password or an isolated in-process fixture test.
Do not label opening alone full PDF validation. --headless-gui exercises
actual draw commands and content without present, --live-smoke requires real nonblank present and
bounded timeout, SKIP exit 77 only for unavailable host/window server. Mandatory live gate treats
SKIP as unverified, not PASS. Use Books/Archive machine-readable release schema after checking actual
project_tools and quality tooling. Record every command/status and platform.

## 11. Definition of done and decisions

A person can install and launch the app, open ordinary supported PDFs locally, see correctly rendered
pages with honest status, navigate smoothly, zoom/rotate without losing position, use outline and
thumbnails, search/select/copy supported text, make and recover local notes/marks, use keyboard and
qualified screen-reader workflows, and safely close/reopen without changing the source PDF.
All phase acceptance checks, full quality and release gates are satisfied on each claimed platform.

Unresolved dependency/platform evidence must be fixed in the relevant owner, not represented by
stubs or documentation alone. In particular, pdflib already exists; implementation does not restart
its sixteen phases. Any required additions are narrowly scoped public consumer capabilities in the
owning project. Do not fork its parsing/rendering logic or unnecessarily create shared reader crates.

Decisions made for this baseline without an explicit user choice: provisional app/crate name,
separate application rather than multi-format Books expansion, Books-matching dual-license proposal,
Linux-first three-platform target, read-only viewer scope with local annotations, confirmed HTTP(S)
link policy, printing/image export deferred (both since added by user decision), digest-based state, theme preserving page colors,
initial resource limits and zoom range. New decisions: use native authentication and repair in V1,
respect reported user-access copy and accessibility permissions, keep decrypted content out of
persistent state by default, offer strict opening, and use sRGB unless output-profile presentation
is qualified. Review these before implementation if desired.
This plan was based on current repository source inspection and existing project standards; no build,
smoke, runtime compatibility, release qualification or application implementation was performed here.
The pdflib roadmap still lists B5, B7 and B8. Its published release report predates some latest commits;
rerun full gates on the pinned current revision, including the isolated coverage build, before asserting
current test counts or release status.
