# Session ownership

The controller thread owns the tab table, command checks and reference counts.
Each tab holds a process-unique identity and separate document, view, configuration,
search and state counters. A new open gets its own limited source and document.
The worker resolves the user path, authenticates, applies the supplied font directory,
counts pages and hashes the acquired bytes. The controller checks currency again
before transferring ownership. A resolved alias selects the existing tab. Failed
or superseded attempts cannot overwrite a working document.

One context per controller uses the pdflib default limits. Those include 1 GiB
input, 50,000 pages, 1 GiB operation work, 1.5 GiB live bytes and four operations.
The controller admits 32 tabs, 64 queued requests and 16 results. Three tasks
execute work. One takes foreground jobs exclusively. The other two service
background work after at most four consecutive foreground starts when both
classes are waiting. Every job holds a lease until the controller collects it.
The 32 MiB thumbnail limit reserves twice the maximum RGBA footprint before
admission to include the callback copy. Library allocations also remain under
context accounting. The consumer may borrow callback data only during the call.

Password entries have no read operation for their raw bytes. The mask counts
Unicode scalar values. Submission transfers up to 127 UTF-8 bytes to the new
job. CryptoLib.Secure_Wipe clears the entry, and the worker clears its buffer
after authentication and on failure or cancellation. The application cannot
guarantee physical erasure of compiler copies, paging or dumps. Clipboard
and accessibility clients have no access to the input. The controller uses
the reported Copy and Extract_For_Accessibility permissions separately.
It denies external text on conflicting permission data and persistence of
document content for all encrypted documents.

A view change requests cancellation and advances the viewport counter. Close
removes admission immediately. A source change drops the digest and invalidates
the installed generation. Worker completions are collected even after closing
or cancellation. The last lease closes the document before the underlying
descriptor. Shutdown stops the queue, drains unpublished work, waits for all
tasks to terminate and destroys the shared context.

## Rendering and lifetime

Viewer_Layout uses pdflib canonical page points. The mapping composes the
library device matrix with a user quarter-turn. A separate origin handles
pan and viewport placement. The inverse anchors pointer zoom. Continuous
offsets use signed 64-bit pixel counts with binary lookup.

The controller owns an LRU of twelve display lists and forty 512×512 RGBA
tiles shared across sessions. A job takes a reference before enqueue and
returns it on collection. Each of the 83 possible jobs can pin at most
one additional 1 MiB tile outside the resident set. The context accounts
the list and raster allocations independently. Dropping cache ownership
never invalidates an active worker's reference. Pressure releases the
affected session's cache. Document replacement and closure retire both
layers. Cache keys omit viewport position and include the session, source
and configuration generations, page, completeness mode and decoding scale.
A zero decoding scale means a full-resolution build. Tile keys additionally
include the zoom, density, rotation, grid coordinates and antialiasing.
The view intent, annotation inclusion, opaque white background and sRGB
output are fixed. The consumer sees incomplete status and quality flags
separately. A fixed appearance flag disallows ordinary text hit mapping
for pages with NoZoom or NoRotate annotations.

Viewer_Images checks opaque RGBA stride and grid origin before retaining
up to 32 shared tiles, each no larger than 1 MiB. Pan changes placement
without changing upload identity. Guikit manages actual device objects
and staging behind the frame fence. No monitor profile is assumed.

## Navigation

The detail request uses a background worker with a document lease and the
same version checks as page descriptions. Viewer_Details copies up to 64 rows
per group with at most 160 Unicode characters per caption. Unsupported actions
lose their target. Password widgets expose the name and a withheld flag.
Navigation uses physical page indices independently of labels. A tab stores
128 positions per direction, including layout, zoom, rotation and pan.

The sidebar holds twelve 96-pixel previews across tabs. A failed request
records the failure for that document and page so redraw cannot spin on
a failed thumbnail. Sidebar images do not satisfy the page smoke test.
Links enter a modal state with no browser request until after successful
presentation and a new Enter press. The launch path uses gio, macOS open or Windows
native URL dispatch. Unsupported platforms and insufficient display
space disable browser launch. Headless checks cannot launch a browser.

## Text operations

Each tab may issue independent search, selection and accessibility requests.
Superseded tokens stay cancelled until the controller releases the job.
Moving the viewport leaves text work valid. Replacing a document cancels all
three operations. Workers check source identity and permissions before returning
text. An accessibility result is separate from the clipboard selection.

Search scans one page at a time in reading order with a maximum of 100 results
per step. The controller resumes a truncated page at pdflib's exact cursor.
At 1,000 retained matches, F3 at the last item requests another window.
Discarding a window prevents wrap. So do errors and incomplete extraction.
No application normalization is applied to extracted text.

Selection resolves carets with a bounded pdflib hit test. Each physical page
contributes a separate range. Pages are joined with LF, form feed, LF.
Output limits reject the range instead of committing a prefix. A fixed
appearance suppresses unsafe pointer mapping and highlight geometry on
that page. The frame rasterizes oriented quads into at most twenty 256-pixel
transparent tiles above the PDF images. An exceeded budget is reported.

## Local state

Viewer_Files and Viewer_Settings adapt Books.Files and Books.Settings from
the revision in DEPENDENCIES.md. The writer task holds one nonblocking
Hostkit lock. It opens regular files with bounded reads, syncs private
same-directory temporaries, atomically installs them and syncs the directory.
TOML preferences are limited to 512 KiB. Per-source JSON is limited to 4 MiB.
The store checks a 128 MiB document budget and limits directory scans to 2048
regular entries. A save retains a previous compatible revision as backup.

The UI associates a tab with an in-memory digest slot only after successful
open. Equal bytes with the same page mapping share a slot. The frame records
the active page and its canonical center. Position writes are debounced and
mark changes schedule an immediate snapshot. A successful response advances
the saved revision only to the submitted revision. A stale base revision,
unsupported schema or incompatible repair basis prevents replacement.
Ordinary headless runs bypass the store. Storage tests supply a unique
temporary directory and exercise the real writer and reader.

## Accessibility and localization

Frame publication builds Guikit accessibility nodes and a parallel table
of command, tab, link and list actions. The event loop attaches the native
window and services Guikit.Accessibility.Session requests. A pending
redraw invalidates old request mappings. Text extraction for a listener
uses a distinct worker purpose. The ordinary clipboard never reads its
result. Dialogs replace document actions while active.

Guikit mirrors rectangles and text for RTL layouts. The viewport moves
to the left of the sidebar and page images keep their PDF transforms.
Input reflects chrome coordinates independently of PDF hit coordinates.
Visible labels sanitize controls and bidi overrides at presentation time.
