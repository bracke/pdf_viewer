# Acceptance record

## M0 — Linux x86-64, 24 December 2026

The dependency survey and probes are complete. A00-05 found two blockers for dependent
work. M1 owns their resolution. No qualification is claimed for any platform.

| ID | Evidence |
|---|---|
| A00-01 | Development and validation builds succeeded for app, tests and tools. Root and child test actions ran AUnit 26. Three tests passed. Reversing the expected headless result in an isolated test copy made the root action fail with exit 1 and one failed assertion. The seed was removed and tests passed again. |
| A00-02 | tools/bin/probe_pdf passed AES-256 owner, restricted user, invalid password and empty-user repair cases, strict rejection, strict display lists, font lookup, geometry, extraction, search, selection, outline, link, field value and missing-AP fallback ink. It checked cancellation, rendering after close, a thumbnail, NoZoom and NoRotate at 144 dpi, every JPX and JBIG2 pixel against independent fixtures, offset tiles, reduced JPX resolution and RGB ICC output. |
| A00-03 | Linux readelf and nm checks passed on application, tests and PDF probe. Native pdflib and zlib symbols were present in the last two. System zlib, Poppler and PDFium negative controls were rejected. The audit covers direct ELF dependencies and known symbol names. |
| A00-04 | [Revisions and owner review](DEPENDENCIES.md) and [fixture provenance](../tests/fixtures/MANIFEST.md) recorded. |
| A00-05 | Open_Memory survived erasing the caller buffer. A same-size edit after Open_File returned stale text without a mutation signal. Guikit produced the expected non-square bottom-clipped quad and changed atlas for new pixels. Four-edge clipping is unavailable. GPU upload and live readback are unverified. |

Used isolated copies of the pinned sibling sources and cached Alire releases because shared
directories were read-only. No application source changes were needed for the mirror.
Alire 2.1.0 resolved gnat_native 15.2.1. The checks were run with the following commands
after updating all three roots as described in README.md.

* `alr exec -- gnatls --version` reported 15.2.0.
* `alr build --validation` and `alr build` succeeded in each root. GPR reported existing
  Giflib interface warnings. Alire warned about the native zlib caret range.
* `alr test` and `alr --chdir=tests test` succeeded.
* `alr exec -- gnatdoc -Ppdf_viewer.gpr --generate public -O obj/pdf_viewer-api` produced an index.
* `tools/bin/check_all` completed the development probes. Help, version and both headless
  modes exited 0. Unknown arguments exited 1. The two A00-05 blockers remain explicit.
* `bin/pdf_viewer --live-smoke` exited 77. GLFW 3.3.10 is X11-only here, with no DISPLAY.
  A private KWin virtual session could not start because the sandbox denied D-Bus socket binding.
  No live or release gate passed on that basis.

## M1 — implementation and outstanding host checks

The first M1 run covered the shared dependencies before session work.

### M1 evidence on Linux x86-64, 24 December 2026

The [two bundles](../upstream/README.md) identify the exact sister changes. The builds used
isolated copies with those sources. The original sibling directories are read-only here.
Both GitHub tree writes returned HTTP 403 (resource inaccessible to the integration).
Direct Git could not resolve github.com. Fast-forwards and patch tree equality were verified
in disposable local clones only. The canonical branches remain at their recorded bases.

| ID | Result | Evidence |
|---|---|---|
| A01-01 | CPU pass | Guikit verified straight RGBA rows, four-edge destination and UV clipping, empty clips and off-screen arithmetic. The viewer probe verified actual pdflib output in the image atlas. |
| A01-02 | Vulkan pass | Two adjacent 2× tiles with different gradients matched every expected pixel across their shared edge. Physical display scaling remains unqualified. |
| A01-03 | Vulkan pass | Transfer counters verified pan reuse, replacement and reupload after device recreation. Readback verified removal. Guikit tests rejected over-budget submissions. |
| A01-04 | Blocked | Guikit check_all passed 195 tests. Books passed 13 tests. Files passed all 21 targeted image regressions. Pdflib passed 211 tests but full check_all failed as detailed below. |
| A01-05 | Pass | Fingerprints of memory and held file bytes agreed. Same-size mutation and replacement invalidated the old source. Reopening identified the new bytes. See the [identity policy](DEPENDENCIES.md). |

Viewer development and validation builds succeeded in all three roots. Root and child
AUnit actions passed four tests. The ELF audit and public probes passed. GNATdoc generated
the public HTML without viewer warnings using leading style. The live smoke returned 77
because no window server was available. Its five-frame sequence checks clipped tiles,
panning, changed pixels, removal and recreation. A skip leaves this gate open.

### Upstream verification

* Guikit and pdflib used their own tools/bin/check_all in the respective build copies.
  Pdflib passed its validation build, negative control, public examples, GNATprove check
  mode, subset checks, 10,000 deterministic fuzz cases (seed 1502) and 23,752 of 24,603
  executable lines (96.54% coverage).
* Pdflib check_all recorded a missing published Inputs summary, a proof failure and the
  resulting failed Linux lane. Moving the summary inside the package fixed publication.
  Regeneration with docs/public_docs.gpr verified all 21 public summaries and no public
  spec warnings. The validation build and 211 tests passed again after this correction.
  The complete gate has no passing run. GNATprove could not connect to its Why3 Unix
  socket (operation not permitted) for the unchanged checked arithmetic unit.
  Windows, macOS and index resolution remained pending. The optional ada_quality
  evidence lane skipped because the isolated tree lacked that checkout.
* Books ran tests/bin/books_tests. Files ran bin/tests from its tests directory with
  FILES_TEST_ONLY set to `atlas|PDF|image|PNG|Vulkan|thumbnail command|thumbnail cache`.
  A wider thumbnail selection passed 36 of 37. The same Git-state assertion at
  files_suite-thumbnails-test_git_marks.adb line 90 failed with the original Files binary.

The first M1 run left the upstream proof and presentation checks unresolved.
Run the upstream gates with local proof-server communication enabled and run
`bin/pdf_viewer --live-smoke` with a usable window server and Vulkan device.

### M1 follow-up on 25 December 2026

Guikit now creates a device and swapchain using VK_EXT_headless_surface on supported
drivers. The viewer tool uses the ordinary Guikit Vulkan submission, presentation,
fences and readback path. On Mesa llvmpipe the five 128×64 frames matched the
expected 40,960 pixels. The two 16×8 gradients were scaled to 32×16 and clipped at
all four edges. The test checked the overlaid toolbar, half-alpha green over black,
unchanged atlas transfer count after panning, a new transfer for replacement,
removal, and fresh upload after device shutdown and recreation. The validation
layer run emitted no diagnostics. This is software Vulkan on an actual swapchain.
Physical monitor scaling, window input and platform accessibility remain unqualified.

Guikit check_all, Books and the targeted Files tests passed with the revised
Guikit bundle. Concurrent builds initially contended for a Humanize linker
intermediate. The subsequent viewer build ran separately from those consumers.

The repeat pdflib gate passed both GNATdoc checks and reproduced 96.54%
coverage. The proof-server connection failed again and thus the Linux lane
also failed. The evidence writer initially lacked an Alire update. Updating
and building tools/evidence explicitly let write_coverage_evidence produce
the 23,752/24,603 summary included in the bundle. This is a separate successful
evidence run. The whole pdflib gate has no passing result. Following the user's
clarification, host-dependent verification is tracked independently while
development proceeds in implementation order.

## M2 — session and worker implementation, 25 December 2026

[Session ownership](ARCHITECTURE.md) documents the controller, limits and policy.
The desktop password widget and document view belong to the desktop phase.
The session layer implements the masked input, challenge and retry states.

| ID | Evidence |
|---|---|
| A02-01 | Session_Checks covered empty path, missing file, empty file, special file, ordinary and irreparable PDFs, empty-password recovery and strict rejection. R2 through R6 each exercised empty, incorrect, user and owner attempts, cancelled challenges and permission gates. Unknown handlers produced no challenge. |
| A02-02 | Concurrent candidates, identical and resolved alias paths, failed strict reload, successful authenticated replacement, stale view rejection, unique tab identities and 32-tab refusal passed. |
| A02-03 | A real 2048-pixel render was cancelled during the worker rendering call. A second reservation exceeded 32 MiB. Saturating the background queue refused further work. Measured peak worker concurrency was within two to three. |
| A02-04 | Close with outstanding jobs and shutdown during admission completed. Context live bytes and preview charges returned to zero after collection. |
| A02-05 | Idle mutation of a scratch PDF invalidated its session and cleared its digest. Input acquisition and hashing use the verified source. |

All three roots built in development and validation profiles. Five AUnit tests passed.
Development check_all passed the strict, repaired and mixed-input CLI cases, native
audits, PDF probes and Vulkan readback. The live window check remained a skip.

## M3 — layout, rendering and caches, 25 December 2026

Six AUnit cases passed. Development and validation builds and check_all completed
with the window check skipped. Public GNATdoc emitted no viewer warnings.

| ID | Evidence |
|---|---|
| A03-01, A03-02 | Negative crop origin, UserUnit 2, all sixteen intrinsic and user rotation pairs, fractional device and zoom ratios, inverse mapping, fit and pointer anchor checks passed. |
| A03-03 | Every tile pixel matched the corresponding full-page render for all four user rotations. The Vulkan probe checked clipping and overlay order independently. |
| A03-04 | Binary lookup in a 50,000-entry index crossed five billion pixels. Excess pages and unrepresentable extents were refused. Background work cannot occupy the foreground worker. |
| A03-05 | Missing substitutes failed strict building. Best effort returned an incomplete list. Render results retain status, quality flags and the last diagnostic code. |
| A03-06 | The public probe verified a 30-pixel reduced JPX grid, full 60-pixel masked grid, bounded thumbnail, decoder denial under a 1 KiB cap and all JBIG2 pixels. Controller tests verified promotion by rebuilding, exact pan reuse, separate rotation keys, 40-slot eviction and release. |
| A03-07 | The fixed appearance fixture retained its 144 dpi bounds and matched whole renders under user rotation. Fixed appearance pages are flagged for hit suppression. Caller output profiles remain disabled in the application. |

## M4 — desktop reader, 25 December 2026

All three development and validation builds and seven AUnit tests passed.
Development check_all passed the generated fixture check, actual PDF headless
frame and native link checks. Windowed presentation and input remain unverified.

| ID | Evidence |
|---|---|
| A04-01 | Empty frame, valid page quads, missing path and encrypted challenge exercised through Viewer_Desktop. |
| A04-02 | The 25-frame desktop test ran on a headless Vulkan swapchain with the validation layer and checked page ink. This does not qualify a physical desktop. |
| A04-03 | Test input selected cover, page pair, odd final spread, continuous, sidebar and focus frames. Large-page offsets are also exercised independently in Layout_Checks. |
| A04-04 | File arguments, tab cycling, close, password typing, chooser and palette input passed. Actual OS drag delivery and fullscreen transitions require a window server. |
| A04-05 | Reader test preserved page across tab switches and exercised zoom and rotation. Session tests rejected an obsolete in-flight render. Physical resize remains unverified. |

The single-directory picker and GLFW callback pattern are adapted from Books at
the revision in DEPENDENCIES.md, under the same dual license. Directory enumeration
runs on a task. The GLFW thread owns rendering, event dispatch and active tabs.

## M5 — navigation and information, 25 December 2026

All three validation and development builds, eight AUnit tests, GNATdoc and
the headless and link checks passed. The live window check was skipped.

| ID | Evidence |
|---|---|
| A05-01 | Navigation_Checks exercised nested direct and named targets and duplicate labels on distinct physical pages. |
| A05-02 | The 34-frame reader test exercised thumbnails, page entry, rotation, back, forward and properties. Layout_Checks independently tested canonical placement. |
| A05-03 | URI policy tests and the generated document covered rejected file links, an inert open action and an HTTPS descriptor. The headless path prohibits launch. Live browser handoff remains unverified. |
| A05-04 | Tests verified a public field value, protected field withholding and the existing generated and stored appearance probes. The properties view uses localized repair and permission messages. |

## M6 — search, selection and clipboard, 25 December 2026

Nine AUnit tests passed. Desktop_Checks reached 51 frames. A live clipboard,
window focus and physical pointer are still unverified.

| ID | Evidence |
|---|---|
| A06-01 | Text_Checks passed case-fold expansion, decomposed query and composed source, line whitespace, ligature, Hebrew, vertical CJK, rotated and hidden text. |
| A06-02 | The desktop exercised selection on a rotated page and removal of the highlight quads. Layout_Checks verified forward and inverse placement independently. |
| A06-03 | Blank-margin rejection, reverse cross-page selection, explicit page-break separator, empty pages and range refusal passed. |
| A06-04 | Tests exercised exact one-match continuation and rejection of obsolete and cancelled queries. UI wraps only after a complete scan of the retained results. |
| A06-05 | Headless input entered a search, navigated, selected and cleared text. Headless copy never touches the host clipboard. |
| A06-06 | R2 through R6 tested denied selection text and independent accessibility admission. Text_Checks verified withheld snippets and suppression on the fixed appearance fixture. |

## M7 — private state and export, 25 December 2026

All three development and validation builds, ten AUnit tests, GNATdoc,
native link and Vulkan probes passed. Live presentation was skipped.
The extended retry and discard test also passed a subsequent validation
build and development run.

| ID | Evidence |
|---|---|
| A07-01, A07-02 | State_Checks compared canonical geometry after copying a PDF, changing bytes, rotation and zoom. A second desktop run restored page 2 and the edited note. |
| A07-03 | Lock contention, missing parent, corrupt JSON recovery and incompatible JSON and TOML schemas exercised. No actual disk-full device was used. |
| A07-04 | Stale writes were refused. The desktop forced a failed backup write, cancelled, retried on close and separately discarded an edit. |
| A07-05 | Parsed exported JSON, checked Markdown escaping, overwrite refusal and confirmation, private path refusal and unchanged PDF digest. |
| A07-06 | Protected state omitted the test quote. Export denial and repair mode mismatch were exercised. |

## M8 — localization and accessibility, 25 December 2026

Development and validation builds in all three roots, eleven AUnit tests,
GNATdoc and the mandatory development probes passed. Live frame skipped.

| ID | Evidence |
|---|---|
| A08-01 | Access_Checks verified 161 keys in English, German and Danish and an English fallback for each Arabic request. |
| A08-02 | The 20-step headless reader test checked document and selection text, activation and selection through the request dispatcher, dialog focus, shortcut conflict refusal and focus restoration. |
| A08-03 | BLOCK for platform qualification. Native assistive technology delivery has no verified live run. |
| A08-04 | Headless input switched to mirrored controls with visible document images and cycled themes. No-text and fixed-geometry states are tested in Text_Checks. |

## M9 — Linux x86-64, 25 December 2026

All three validation builds, 13 AUnit tests, development check_all and
leading-comment GNATdoc passed. Live presentation returned 77.

| ID | Evidence |
|---|---|
| A09-01 | Corpus_Checks matched seven reviewed page rasters and expected text order. The tile, text and workflow suites also passed. |
| A09-02 | Structure and fuzz regression sweeps completed with strict and repair opening. Limit_Checks exercised every preview edge size. |
| A09-03 | Both two-hour runs passed. The first completed 156,034 cycles and the release build completed 209,644. Each cycle completed one search and two current tiles and retired all session charges. Peak library bytes were 1,704,299 in each run. These figures do not measure total RSS or driver memory. |
| A09-04 | Mutation, replacement, stale completion, source identity and restricted state tests passed. System-call tracing was unavailable. |
| A09-05 | Clean gcov measured 3711 of 4117 lines (90.13%). GNATprove flow passed. Proof remains blocked by the Why3 client connection failure. |

SPARK covers the pure work budget arithmetic in Viewer_Limits. It proves
no properties about workers, ownership, platform bindings or PDF semantics.
Those units use tasks, controlled resources and foreign interfaces outside
this proof project. Their runtime invariants are exercised by the tests.

## M10 — Linux x86-64, 25 December 2026

**Release blocked.** The full schema-1 report returned exit 1. Of 35 required
gates, 26 passed, four failed, four were missing and one was skipped. The
full run started before the final metadata and proof-project naming changes.
Later checks are recorded separately and do not replace the original results.

| ID | Evidence |
|---|---|
| A10-01 | Clean full-graph release builds of the app, tests and tools passed in a new tree. After the final changes all three validation and release builds passed again. Development profiles were restored in the build tree. |
| A10-02 | Development check_all, 13 AUnit tests, GNATdoc, flow, ELF audits and clean gcov passed. Final coverage was 3,741 of 4,137 lines (90.42%). Proof, upstream release and quality checks have outstanding failures. |
| A10-03 | Linux staged and private-prefix starts, opening basic.pdf with a different working directory, exact asset checks, refusal to uninstall changed files, preservation of unrelated files and removal passed. |
| A10-04 | Desktop entry validation passed. Live presentation skipped with exit 77. Native screen reader, input and association transcripts are missing. Windows and macOS installer tools compiled on Linux. No native build or qualification on those systems was performed. |
| A10-05 | A negative run omitted the native PDF probe and added an unexpected file to the staged package. The report marked the probe missing, package verification failed, and live presentation skipped. It returned 1. The full run also rejected unsatisfied gates. |

The full release check failed run_gnatprove, pdflib_release, quality_measurement
and quality_compliance. The missing gates were platform_accessibility,
platform_input, file_association and pdflib_quality. The skipped gate was
run_live_smoke. The release soak produced 419,288 tiles and 209,644 searches
in 7,200 seconds. Its earlier development counterpart produced 312,068 tiles
and 156,034 searches. The development run began before the arithmetic was
moved into Viewer_Limits. Neither run exercises physical GPU memory pressure.

The full upstream pdflib gate passed 211 tests, 96.54% coverage and documentation.
The deliberate failing assertion was a separate negative control. Its checked
arithmetic proof also failed at the Why3 connection. B5 for this integration
has no verified Windows or macOS commit results. B7 still lacks native index
resolution for zlib, jpeglib, textrender, imagelib and giflib. B8 needs current
integrated quality evidence. Changes to pdflib and Guikit remain in the
[verified bundles](../upstream/README.md).

### Follow-up checks

The updated desktop test reproduced independent failures on two different
documents. Discarding one pending save preserved the other. The 32-step
accessibility workflow verified the selected ninth tab remained on screen,
menu focus delivery, list selection and tab activation. All 13 tests passed
again against the package build in the workspace.

The initial development assessment was invalidated by concurrent source edits.
The full gate used the installed Ada Quality executable. A separate frozen
assessment used Ada Quality 76897d1 from the pdflib roadmap with the standard
quality policy and a fresh database. It completed with 29 of 33 indicators
passing, including coverage, documentation, credential scanning and canonical
release fields. Four indicators remain unsatisfied.

* SRC-03 found 40 files with subprogram complexity above the configured limit.
* SRC-05 found 38 broad exception handlers including cleanup and task boundaries.
* DEP-02 identifies the required local development pins.
* PRF-01 could not complete proof. The project is now named pdf_viewer_spark.gpr
  for dedicated SPARK discovery. GNATprove flow passed on the renamed project.

Improve listed the registered viewer and Quality Manager doctor returned ready.
The exact local transcripts are under obj/evidence. The full run is in
full/obj/release-report.json there. quality-frozen.json records the independent
assessment. The logs are generated build artifacts.

## Reader feature follow-up, 25 December 2026

The viewer now exposes 100%, preset and numeric zoom, a separate cover option,
individual sidebar sections, removal of a single recent path, Alt assignments
and selection and clipboard editing in ordinary text fields. Search result
activation, field values and zoom percentages are exposed through the
accessibility tree. The macOS application installs its document handler
before GLFW initialization. Confirmed web links use the host dispatch path
on Linux, Windows and macOS.

* All three roots built in development, validation and release profiles using
  the integrated sibling copies. The source, test, tool and catalog directories
  matched the workspace. All 13 tests passed, including the release binary run.
  check_all passed the bounded stress, PDF, link and headless Vulkan probes.
  GNATdoc completed with warnings enabled. The three catalogs have 173 keys each.
* Clean instrumentation measured 4,027 of 4,451 viewer lines (90.47%).
  The updated fingerprint is in coverage/gcov-summary.txt. Flow analysis passed.
  Proof failed when GNATprove could not connect to its Why3 server.
* Linux packaging and package verification passed. A temporary prefix install
  passed catalog, structure, Unicode path, reader and unchanged source checks.
  The verifier rejected an incorrect MIME entry. Uninstall succeeded.
  Both live frame and installed window checks were skipped with no display.
* The release preflight returned 1 with 11 passed, 1 skipped, 4 missing
  and 19 unverified. It omits extended validation by design. The earlier full
  report and two-hour runs above describe an earlier build. The current build
  has no native input, desktop association or screen reader attestation,
  Windows or macOS run, or new upstream quality sign-off. No platform qualifies.
  See obj/evidence/features-* for local results and upstream/README.md for
  the integration commits still pending in the sibling repositories.

## Local marks, input and coverage follow-up, 25 December 2026

The renderer now uses each local mark's saved color. C in the mark list
cycles four named colors. Temporary text selection uses a separate tint.
Tests check four adjacent quads in one tile, transparent gaps, color
changes, clearing an edited note and the resulting JSON and Markdown.
The state reader validates dates, labels and rotation before committing
a decoded snapshot. Export checks reject embedded nulls and reuse one
destination identity for source and private state comparisons.

The reader defers drops and native open requests while a dialog, text field,
password or queued file operation owns input. Desktop playback checks
a drop during page entry. Background save errors retain the previous
dialog for retry and cancellation. The main input handler now dispatches
to smaller routines for modal input, text, navigation and pointer actions.

* All 13 tests passed in development, release and instrumented runs.
  Application, tests and tools built in validation and release profiles.
  GNATdoc, GNATprove flow, link audits, the bounded stress test, PDF
  probes and Vulkan readback passed. Each catalog has 177 keys.
* A run after a release build exposed a profile mismatch in check_coverage.
  The driver now requests development profiles explicitly and instruments
  into obj/coverage. Starting from a release build, all 17 units produced
  data and gcov measured 4,182 of 4,601 executable lines (90.89%).
* A diagnostic scan using the Ada Quality complexity routine and the
  Project_Tools handler scanner found 33 files above the complexity
  threshold and 28 broad exception handlers. This scan does not constitute
  a fresh full assessment. The previous upstream and quality blockers remain.
* Linux packaging, installation and the installed headless checks passed.
  The live window check returned 77. Native screen reader, input and file
  association attestations remain absent. Proof failed at the Why3 socket
  connection. The release preflight returned 1 with 11 passed, 1 skipped,
  4 missing and 19 unverified. No new two-hour soak or full release report
  was run on this build. See obj/evidence/reader-* for local results.
* Both upstream bundles verified against the original sibling checkouts.
  Their main branches remain at the base commits listed in upstream/README.md.

## Source review, 25 December 2026

The desktop now dispatches frame preparation, input, commands and background
results through smaller routines. Worker diagnostics are captured where the
job runs. Session cleanup retains its original ownership and cancellation
checks. Test scenarios and release probes have separate checks for each
stage. The local scan using the Ada Quality complexity routine found no
subprogram above 15. The largest source file is under 1,000 lines.

The first scan counted 28 broad handlers. Ada Quality also found two in
tests/fixtures. Of the 30 handlers, five now name the expected exceptions.
Twenty-two clean up and propagate the original failure. The writer, browser
and session worker each return an explicit failure through their normal
completion protocol so that callers can finish waiting. The remaining
25 handlers carry individual audit comments at the exception boundary.
File publication now handles errors during temporary name generation,
rejects an empty destination and preserves unexpected failures after
cleanup. A new measurement cannot reuse a stale quality report.

GNATprove flow succeeded for Viewer_Limits. Proof again failed at the
Why3 socket connection with operation not permitted. The integrated
library revisions are unchanged. See upstream/README.md for the separate
patch checks against newer local history.

The validation builds of tests and tools passed. Before the fixture audit,
the instrumented tests passed all 13 groups and gcov counted 4,445 of
4,884 executable lines (91.01%). The viewer returned 77 for live smoke.
X11 could not open display :0 and Wayland denied the display connection.

The independent assessment confirmed maximum complexity 15. Its first
run identified the two scratch-file cleanup handlers in Check_Sources
and rejected the coverage fingerprint because the assessed copy omitted
.gitignore. The source copy now includes that file. A separate clean build
measured 4,447 of 4,884 lines. All 13 release tests, GNATdoc, link audits,
Vulkan readback, PDF probes and the five-minute release stress run passed.
The stress run completed 4,338 rounds and 8,676 tiles. Linux installation,
installed headless checks and removal passed. Live presentation returned 77.

An isolated Ada driver exercised Viewer_Files.Write under 1,024-byte and
zero-byte process file limits and a read-only directory. The old file
survived each failed replacement. The limit cases left no temporary file.
A subsequent unrestricted write committed 8,192 bytes. These checks cover
short writes and permissions without reproducing physical disk exhaustion.

After auditing Check_Sources, a fresh instrumented run passed all 13
groups and again measured 4,447 of 4,884 lines (91.05%). This final
run supplies the checked-in coverage summary.

## D37 integration check, 25 December 2026

Both original repositories rejected writes to .git/FETCH_HEAD on the
read-only filesystem. No local branch was updated by this check. In isolated
clones, Guikit fast-forwarded from 775fd03 to d644c80 and pdflib from
a142763 to ec6a792. The latter combines the earlier integration at 829bbcb
with the two D37 commits. The viewer build used matching source trees.
Concurrent uncommitted pdflib work was excluded.

* PASS — All three viewer roots built in validation and development profiles.
  The 13 viewer tests passed. Development check_all passed the link audits,
  bounded stress test, public PDF probes and headless Vulkan readback.
* BLOCK — A01-04 remains open. Pdflib passed 229 of 231 tests. Both P06-02
  failures reproduced on unmodified a142763. The tests expected unsupported
  features for /P14 and a patterned stencil mask. Both returned success.
  The candidate still carries earlier coverage evidence. The failed suite
  prevented a new coverage measurement.
* SKIP — Live frame presentation had no window server.

The local logs under obj/evidence are d37-viewer.log, d37-viewer-tests.log,
d37-pdflib-tests.log and d37-baseline.log. The isolated merge is preserved
in pdflib-d37-candidate.bundle in that directory.

## Sister merges and review fixes, 25 December 2026

The original local main branches now carry the integrations. Pdflib moved from
a142763 to ec6a792 from obj/evidence/pdflib-d37-candidate.bundle. Guikit moved
from 775fd03 to d644c80. Both were fast-forwards and neither was pushed. The
concurrent uncommitted pdflib work touched no merged path and kept its status.
The viewer checkout became a Git repository with an initial import at 16c342f.

A review of the guikit merge found two defects. Guikit 08c5f0c refuses an
image frame when the icon atlas binding is not current instead of drawing it
with its images hidden. Large previews again shrink beside exact image tiles.
A regression test failed without the change, and all 196 guikit tests passed.
The validation build passed. The uncommitted Device_Memory work in that
checkout was excluded from the commit and left unstaged.

A source review of the viewer found six defects. Commits 4e65712, e3876e2 and
439b07b fix them, and a follow-up review found two gaps in those fixes.

* Sidebar previews and details panels no longer set the tab result, so one
  undecodable page leaves the document readable.
* Tile jobs reserve their raster, the frame-thread transfer copy and a
  display list allowance. Cached deliveries reserve the copy. A tile refused
  while work is running is retried. Pdflib's profile bounds the real list size.
* A caret past the end of a page resolves to its end. Limit_Checks now
  expects this instead of Invalid_Argument.
* The chooser offers and resolves no parent at "/", a drive or a share root.
* The saved window size uses screen coordinates instead of framebuffer pixels.
* A tab without a free state slot marks settings dirty only when the recent
  list changes.

Each new regression check failed on the unfixed source. The window size fix
has no headless test.

* PASS — All three viewer roots built in validation and development profiles.
  The 13 viewer tests passed. Development check_all passed 14 checks covering
  the link audits, soak, public PDF probes and headless Vulkan readback.
* PASS — check_coverage measured 4466 of 4903 lines (91.08%) on 439b07b.
  coverage/gcov-summary.txt still records the release-report measurement for
  the earlier source fingerprint.
* BLOCK — A01-04 remains open on the two pdflib P06-02 failures. The four
  rendering defects found in the uncommitted pdflib D37 work were left to its
  owner.
* SKIP — Live frame presentation had no window server.

An Ada Quality source scan of all 87 tracked Ada files with the standard
policy then found no unaudited broad handlers. The fixes had raised Draw_Page
and the Limit_Checks body above the complexity limit of 15. Draw_Page now
requests missing tiles through a nested procedure, and Limit_Checks has
separate charge and chooser checks. The repeated scan reported no SRC-03
finding. Its one remaining DOC-01 finding is pdf_viewer_main.ads, whose
leading comment documents a library procedure rather than a package. The
earlier lists of 33 to 40 complex files and 28 to 38 handlers predate the
refactor recorded in obj/evidence/refactor-quality.json. Validation builds,
the 13 tests and 14 development checks passed again. Live frame skipped.

## Encrypted documents and passwords, 30 December 2026

At the user's request, writes from encrypted documents and copies with new
passwords, on pdflib D60 (uncommitted in pdflib when this was recorded).
Arranging, merging, splitting, redacting, smaller copies, signing, page images
and unchanged copies of encrypted documents ask for the password and check the
permissions; new PDFs keep the opening password and permissions under AES-256
with an owner password nobody knows. Rewriting an encrypted file's pages in
place stays refused. "Save a copy with a password as" and "Save a copy without
a password as" need owner access to an encrypted document.

- State_Checks.Check_Encrypted_Writes passed: the password is asked for; the
  arranged copy needs a password, opens with the same one at revision 6
  without owner access, and not with the old owner password; arranging and
  redaction are refused where the permissions forbid them and allowed with the
  owner password, whose copy opens with owner access and the same
  permissions; smaller and redacted copies keep the protection; a page image is
  written; pages are not rewritten into the encrypted file; a protected copy of
  a plain document needs its password, gives print and forms but not copy,
  change or assembly, and its permissions password gives owner access; a new
  password for an encrypted document is kept while its own is asked for; the
  user password neither changes nor removes the protection and the owner
  password does both.
- Fault checks: without the permission check the test failed at "arranging
  refused when assembling is not allowed"; with the opening password as owner
  password it failed at "without owner access". Both restored.
- The 13 tests and 14 development checks passed. Validation builds passed in
  all three roots; the tests' first validation link failed while the root's
  validation build ran and passed when rebuilt. Live frame skipped.

## Stamped copies and comment exchange, 30 December 2026

At the user's request, copies with text on every page and comments exchanged
with other PDF readers, on pdflib D61 and D62 (pdflib 05fb4b8). Four commands
write a copy with a footer, a header, a watermark or Bates numbers, asking for
the text (offered ready to use) or the first number, then the path. "Export
comments as" writes the marks to XFDF, or FDF for a path ending in .fdf;
"Import comments from" reads such a file on the writer task and adds its
annotations as marks in one step to undo.

- State_Checks.Check_Stamps_And_Comments passed: a footer, a watermark and
  Bates numbers from 0041 are written; text Helvetica cannot draw, an existing
  path without approval and the source itself are refused; a note, a
  rectangle, an arrow and a stamp go to XFDF and FDF and come back with their
  kinds, texts, colours, widths and points; Put_All adds them with new
  identities as one step to undo; a PDF and a missing file are refused.
- Desktop_Checks.Stamp_Comment_Check passed: the footer command offers
  "Page {page} of {pages}", asks for the path and writes "(Page 1 of 1)"; an
  XFDF file's note is added and its caret left out ("Marks added: 1  left
  out: 1"); the marks are exported to FDF with the note.
- Fault checks: with every colour imported as the first slot the state check
  failed at "the note, its text and colour"; with the stamp text not kept the
  desktop check failed at stage 4. Both restored.
- Validation and development builds passed in all three roots; the 13 tests
  and 14 development checks passed. Live frame skipped.

## Whole-document exports and the document's own comments, 30 December 2026

At the user's request, a whole document exported as page images or text, and the
document's own comments in exported comments files, on pdflib D63.
"Save every page as PNG images" writes each page as the single-page export does,
to the chosen name with "-N" before ".png", checking every name first. "Save the
text as" writes every page's text to one UTF-8 file, a form feed between pages.
"Export comments as" writes the document's own annotations, as the tab changed
them, before the marks, and is offered for any document.

- State_Checks.Check_Document_Exports passed: a page and a blank page are written
  to every-1.png and every-2.png, both PNG, with no file under the chosen name;
  refused without the copy permission or for another ending; a taken page file
  stops the export before anything is written unless replacing is approved; the
  text holds the first page's "Reader", then a form feed; the source is never
  the text file's path. A PDF with a note and a rectangle exports both, and
  removing either one leaves it out.
- Fault checks: exported without the tab's edits, the removal check failed
  ("each annotation left out when removed: 0"); with a line feed for the form
  feed, the text check failed. Both restored; the suite passed 13 of 13.
- Validation and development builds passed in all three roots; the 13 tests and
  14 development checks passed. Live frame skipped.
- pdflib's gate: everything passed except the dependency-link-closure lane and
  the Linux lane with it, which fail on zlib's foreign imports as before. The
  Windows and macOS lanes and the release dependencies are pending.

## Stamps in other alphabets, 30 December 2026

At the user's request, headers, footers and watermarks in any script, on pdflib
D64, which embeds a TrueType font the caller names. Viewer_Stamp_Text leaves
Latin text to Helvetica; other text is laid out with Guikit.Bidi (Arabic joined,
mirrored, right-to-left runs reversed), {page}, {pages} and {bates} held as
superscript digits meanwhile so that they sit as the numbers they become, and
drawn in the first of the bundled DejaVu Sans and common system fonts that has
every character. The hints no longer ask for Latin letters, and Arabic, Hebrew,
Farsi, Urdu and Yiddish have footers and watermarks in their own words.

- State_Checks.Check_Stamps_And_Comments passed: Hebrew is shown right to left
  with the page number at the line's end, also when the line starts with it;
  Arabic is in joined forms; Latin text is left as it is and for Helvetica; a
  missing font is passed over for the next; a footer in Greek, Hebrew and Arabic
  is written with the font embedded and its Greek read back from the copy; a
  CJK character the font lacks is refused.
- Fault checks: with no font passed, the footer check failed ("a footer in
  Greek, Hebrew and Arabic"); with the placeholders left as their stand-ins,
  the Hebrew check failed. Both restored; the suite passed 13 of 13.

## Comments in other alphabets and image formats, 30 December 2026

At the user's request, two more exports. Text boxes, stamps and filled-in field
values written into a copy are drawn in an embedded TrueType font when they
are not Latin (pdflib D65, which shares D64's font embedding through
Pdflib.Internal.Embedded_Fonts). Viewer_Stamp_Text.Appearance chooses the font
as for stamps and lays each line out with Guikit.Bidi. Page images are written
as PNG, JPEG (jpeglib, quality 90) or TIFF (Viewer_Image_Files: little-endian
RGB, Deflate through zlib, resolution recorded), chosen by the path's ending,
at the resolution of the new Export setting (72, 150, 300 or 600 DPI).

- pdflib D65-01 passed: a field, a free text and a stamp in Greek and Hebrew are
  drawn in the embedded font, the value kept in reading order; a missing font
  is refused with nothing written. Fault checks (the display order ignored, the
  font objects left out) failed it; restored, 307 of 307 D tests passed.
- State_Checks passed: a Hebrew and Arabic text box is written with the font
  embedded and Latin comments are left to Helvetica; a page with a black box
  saved at 300 DPI as PNG, TIFF and JPEG decodes to one size, the TIFF equal to
  the PNG pixel for pixel and the JPEG close to it; a page at 72 DPI as TIFF;
  an ending of no image refused; the resolution applied from the settings form
  and kept when the settings are saved.
- Fault checks: with Helvetica always chosen, the text box check failed; with
  JPEG paths written as PNG, the JPEG check failed; with the TIFF's pixels left
  white, the TIFF check failed. All restored; the suite passed 13 of 13.

## Standard fonts in exports, 30 December 2026

At the user's request. Testing JPEG and TIFF showed that a page in Helvetica
came out blank: Viewer_Copies.Open, which every export, print job and
comparison uses, never gave the document the bundled URW fonts that the
window's sessions get. Open now sets them (Viewer_Copies.Standard_Fonts: beside
the program, else under the working directory or its parent).

- State_Checks.Check_Document_Exports passed: the sample page saved as PNG has
  its Helvetica text drawn.
- Fault check: with the fonts not set, it failed ("its Helvetica text drawn: 0").
  Restored; the suite passed 13 of 13.

## Text as HTML, RTF and Word, 31 December 2026

At the user's request, the text export also writes .html, .rtf and .docx.
Viewer_Document_Files recovers blocks from the lines pdflib extracts: a line
1.25 times the page's median line height or more is a heading (1.6 times a
title), lines of one size less than 0.8 of a line apart are one paragraph, and
a hyphen at a line's end is joined. A .docx is three parts (content types,
relationships, document) zipped by the viewer, each Deflate compressed through
zlib, with its own CRC-32, since zlib writes multi-part archives only from
files.

- State_Checks.Check_Document_Exports passed: two pages as HTML, RTF and Word,
  the page break or rule between them; the Word parts read back through
  Zlib.Extract_ZIP, which checks their CRCs; a 24-point line a heading over two
  12-point paragraphs, the hyphen joined; an ending of no text format refused.
- Fault checks: with headings never recognised, the heading check failed; with
  a wrong CRC, the Word document failed (INVALID_CHECKSUM). Both restored; the
  suite passed 13 of 13.

## Styled export and the reflow view, 31 December 2026

At the user's request ("do 4 and 5"), the HTML, RTF and Word exports keep the
look of the text, and a reflow view shows a page's text wrapped to the window.

pdflib D68 gives each font of a display list its name without the subset
prefix and a style (bold, italic, serif, fixed pitch) from its descriptor and
name, and each glyph the Text_Run it comes from. Viewer_Document_Files now
keeps runs of one style in each block, with the run's size from its font size
and matrices and its colour from its fill. Columns are found from the line
segments first: at least three wholly left and three wholly right of the
middle, few across it, each side at least 0.45 of half the page wide; such a
page is written left column first, and its lines are never a table. A table is
two or more rows (lines within half a line of the same height on the page) of
2 to 20 cells lined up one by one; it goes where its first line comes in
pdflib's reading order. Pictures are the page's shown images of 16 points or
more, at most 64, cut from a 150 DPI rendering and encoded as PNG. HTML puts a
span per run, column-count on a two-column page and pictures as data URIs; RTF
font and colour tables, \cols2 sections, \trowd tables and \pngblip
pictures; Word w:rPr runs, w:cols sections, w:tbl tables and pictures as
word/media parts with their relationships.

The reflow view is a fourth text job, Reflow, run on the worker with the
document's permission to copy text: the export's layout of one page, without
pictures. The window wraps it with Guikit.Text_Preview.Wrap in a column of at
most 72 characters, titles in blue and headings in gold (guikit draws text at
one size), a table row to a line with its cells between bars. Ctrl+Alt+R
toggles it (F4 already cycles the sidebar's sections), the arrows and wheel
scroll it, Esc leaves it. Reflowed rows are published to the accessibility
tree as static text.

- State_Checks.Check_Document_Exports passed: a two-page document with a red
  20-point Helvetica-Bold heading, a Times-Italic line, a three-row table, a
  60 by 40 point picture and a two-column page gives each in HTML, RTF and Word
  (styles, `<table>` / `\trowd` / `w:tbl`, a PNG data URI / `\pngblip` /
  word/media/image1.png with its relationship, column-count / `\cols2` /
  `w:cols w:num="2"`), the picture after the table and before the text below it.
- Desktop_Checks.Reflow_Check passed: the heading, italic line and table rows
  shown as rows, the next page's two columns left first and wrapped, scrolling,
  and Esc showing the page again.
- Fault checks, each restored: cells joined without bars failed Reflow_Check
  ("bounded reflow 1"); Esc not leaving the view failed it ("reflow 0"); every
  page one column failed both checks ("the left column first"). The suite
  passed 13 of 13.
- pdflib D68-01 passed with pdflib's 316 tests.

## Layers panel and flattened copies, 31 December 2026

At the user's request ("do 1 and 2"), Details lists a document's layers and
switches them, and "Save flattened copy as" writes a copy whose comments and
form fields are part of its pages.

pdflib D69 lists the layers as /D /Order presents them (labelled collections,
nested groups, radio groups and locks) and takes callers' choices through
Display_Lists.Build, applied after the configuration's own settings and before
usage application, which never overrides a chosen group. Viewer_Layers reads
the list in the Verifying job and applies the radio-group and lock rules; a
switch bumps the tab's configuration version, so tiles, thumbnails, text and
the reflow view are made again, and Details rows of the new Layer kind switch
on Enter or a click. Printing and the exports still draw the document's own
setting.

pdflib D70 writes the flattened copy through Write_Replacing: every annotation
but links is taken off and, unless a pop-up, Hidden, NoView or Invisible of an
unknown subtype, drawn as a form XObject fitted to its /Rect, an appearance
pdflib makes from the entries when it has no stream, inside /OC marked content
when it has a layer; /AcroForm is left out. Viewer_Flattenings first writes the
tab's marks, field values and annotation changes into memory with the copy
writer, then flattens those bytes. pdflib D71 came from it: every page copy left
out /OCProperties and showed layers that were off; copies now keep each
document's layers, joined across merged documents with their base states.

- Desktop_Checks.Layers_Check passed: Details lists the fixture's layers,
  switching Beta shows its square, Delta switches Beta off (radio group), Gamma
  is locked, and the reflowed text follows.
- Desktop_Checks.Flatten_Check passed: the command, its hint and the save
  through the window; the copy has no annotations and no form, and its page
  alone shows the square and the field.
- State_Checks.Check_Document_Exports passed: the sample flattened with the
  tab's note and rectangle, and the annotated copy flattened, each look as the
  marked page with its annotations within 8 pixels; the sample's own link stays.
- Fault checks, each restored: the radio rule off failed Layers_Check ("one
  layer of a radio group on"); no choices passed failed it ("bounded layers
  check 3"); flattening without the marks failed Check_Document_Exports (659
  pixels). The suite passed 13 of 13.
- pdflib D69-01, D69-02, D70-01 to D70-03 and D71-01 passed with pdflib's 322
  tests; fault checks: usage overriding a choice failed D69-02, the matrix
  ignored failed D70-01, no made appearances failed D70-03, and no base-state
  rule failed D71-01.
- CI: run 52942775189 failed to build on Linux and Windows because the
  workflow pinned pdflib before D68. The pin is moved; it needs pdflib's D69 to
  D71 commit once pushed.

## Printing and exports follow layers, and spreadsheets, 31 December 2026

At the user's request ("do printing following layers, spreadsheet export"),
printing, page images and the text exports use the layers switched in Details,
and "Save the text as" writes CSV and Excel spreadsheets.

pdflib D72 lets Annotation_Copies.Write start a copy with layer choices: its
update names a new /OCProperties whose /D lists each chosen group in /ON or
/OFF and whose /AS usage entries leave the chosen groups out, so the copy
shows them as chosen when viewed and printed. Printing writes that copy when
layers were switched, with or without the marks as the job asks, and the
pictures printed or exported are drawn with the choices; the text export
builds its pages with them. The PDF copies keep the document's own settings.

The spreadsheet formats reuse the table finding of the Word export: a table's
cells go in their cells, below the rows before it, every other heading or
paragraph in a row of one cell, and pictures are not cut. CSV (RFC 4180,
UTF-8, CR LF) puts an empty row between pages; the Excel workbook has a sheet
a page of inline strings, zipped as the Word package is.

- State_Checks.Check_Printing passed: a print with Beta switched on and Alpha
  off hands lp a copy whose layers start "Alpha off, Beta on", without notes;
  without switches the document itself goes.
- State_Checks.Check_Document_Exports passed: the layered fixture's text
  follows the switches; the rich fixture as CSV starts with its six rows and
  "Name,Age", and as Excel has a sheet a page with the table at A3:B5.
- pdflib D72-01 passed with pdflib's 323 tests; fault check: the /AS entries'
  groups kept failed D72-01 ("VIEW: the copy wwrrrr").
- Fault checks, each restored: printing without the layer choices failed A07
  ("printed with the layers switched"); the text export without them failed
  A07 ("the text as the tab switched them").
- The suite passed 13 of 13 on Linux.
- Windows CI fixes for run 52960084828's eight failures, still to be seen on
  Windows: .gitattributes checks every file out byte for byte (the toolbar
  icons' CR LF broke their parser); the checks release the writer lock before
  removing their folders; paths are compared as Windows spells them; the
  replaced-source fixture uses Hostkit's replacing rename; and the print check
  stops at the dialog on Windows, where no stand-in spooler runs.

## Pictures on pages, 31 December 2026

At the user's request ("do 2", placing a picture on a page), "Save a copy with
a picture as" puts a picture in a box drawn on a page into a new PDF.

pdflib D73 gives Page_Copies.Stamping a list of pictures, each an encoded image
Imagelib decodes, a page (or every page), a box on the page as shown and an
opacity. Each is written once as a FlateDecode RGB image with a DeviceGray soft
mask when it is not opaque, and the stamp form of D61 draws it fitted into its
box, proportions kept and centred.

The command uses the two clicks of cropping and redaction: the box is canonical,
on the page clicked, which is the space the stamp form draws in. The picture
file is checked to exist when its path is given and read on the writer's
thread as the copy is written; one that does not decode is refused.

- pdflib D73-01 (placement, transparency, fading, every page with a page turned
  by /Rotate) and D73-02 (refusals) passed with pdflib's 325 tests; fault
  checks: no soft mask failed D73-01 ("the pictures as images with their
  transparency"), a picture stretched to its box failed it ("keeps its
  proportions").
- CI run 52960084828: Linux passed; macOS on ARM passed 12 of 13, the media
  check reading a pause before the player had posted where it stopped, which
  Viewer_Players now posts before the phase; macOS on Intel aborted at once
  without output, so CI now prints macOS's crash report when the suite fails.
- Desktop_Checks.Picture_Check passed in A04, with the suite at 13 of 13: the
  command switched off with Escape and on again, a box of one click refused,
  a box around the page's middle drawn, a path with no picture refused, and
  the red picture saved; the copy is red at the middle, the page's at its
  corners, and keeps its text. Fault checks, each restored: the picture file
  not read failed A04 (the copy refused, stage 23); the box put at the page's
  left edge failed it ("the picture at the page's middle").
- Guikit's e3080aa draws joining scripts through the new shaping crate, which
  every application pins; the three manifests now pin it.

## Pictures on every page and a preview, 31 December 2026

At the user's request ("do the picture on every page and preview"), Shift on
the second corner puts the picture in the same box on every page, as Shift does
for cropping, and the copy gives pdflib D73 page 0. Once the picture's path is
taken, Viewer_Picture_Preview reads and decodes it on a task of its own, at most
1024 pixels a side, and while the new PDF's path is asked for each page the
picture goes on shows it in its box, fitted and centred as the copy fits it.
A file that does not decode is reported then; the preview is dropped when the
dialog is left or the copy is started.

- Desktop_Checks.Picture_Check now uses two pages: the box drawn with Shift
  waits for the decoded 20 by 20 red preview, saves, and the copy is red at the
  middle of both pages; the preview is gone after it. A second box without
  Shift puts the picture on page 1 only. The suite passed 13 of 13.

## Fast web view, 31 December 2026

At the user's request ("do 5", fast web view), "Save fast web view copy as"
writes a linearized copy (ISO 32000-2 Annex F) through pdflib D74's
Linearized_Copies, with the marks and filled-in fields written in first as
the flattened copy does. The command is off for encrypted documents, which
pdflib refuses, since their strings are encrypted for object numbers the copy
changes.

- pdflib D74-01 and D74-02 passed with pdflib's 327 tests; fault checks: the
  first page's hint offset off by one failed D74-01 ("the page table gives the
  first page's place"), inherited attributes left off the pages failed it ("the
  first page carries the attributes it inherited").
- pdflib's new tools/bin/linearize_pdf wrote copies of the six corpus files and
  of local books of 7 and 119 pages: pdfinfo reports each "Optimized: yes" with
  its page count, and mutool draws every page the same as the source's. qpdf,
  which checks hint tables in full, is not installed, so the hint tables are
  checked only by D74-01.
- Desktop_Checks.Linearize_Check passed in A04, with the suite at 13 of 13: the
  command run on two pages that inherit their media box, the copy starts with
  its linearization dictionary for two pages, both pages read as before, and
  the source is unchanged.
  Fault check, restored: the command writing a flattened copy instead failed
  A04 ("the linearization dictionary starts the copy").

## Fast web view of protected documents, and CI fixes, 31 December 2026

At the user's request ("do 5", fast web view for protected documents), pdflib
D75 lets Linearized_Copies decrypt an encrypted document and seal the copy with
AES-256 when given a protection, and "Save fast web view copy as" opens a
protected document with its password and keeps the copy protected as the other
copies do. The command is no longer off for protected documents.

- pdflib D75-01 passed with pdflib's 328 tests. Fault checks, each restored:
  the hint stream left in the clear, the encryption dictionary's offset wrong
  and encrypted streams copied without decrypting each failed D75-01.
- pdflib's tools/bin/linearize_pdf, which now takes the source's password and
  new passwords, linearized the RC4 40 and 128-bit and AES 128 and 256-bit
  fixtures in the clear and sealed, and the 119-page local book sealed: pdfinfo
  reports each "Optimized: yes", the sealed ones AES-256 and refused without a
  password, and mutool draws every page as the unprotected source.
- Desktop_Checks.Linearize_Check passed in A04 with a second run on a document
  protected with an owner password and an empty user password: the copy is
  linearized, encrypted with revision 6, its content not in the clear, and
  reads as before. Fault check, restored: the copy written without the
  protection failed A04 ("and protected, its content encrypted"). A first try
  of that fault check stopped earlier in A04 at In_Place_Check ("the saved
  marks leave no state behind 1"), which the change cannot reach and which
  passed in every other run; its message now names what was left behind.
- CI run 52990117617: Linux passed. Windows failed "printers found through
  lpstat", which on Windows asks GDI, not the fake lpstat; the check now leaves
  that and the GDI refusal, which would print on Windows, to the other hosts.
  macOS on ARM failed "hearing went on while paused": the check paused 0.1 s
  after the start, before the output had played anything; it now waits until
  the position moves and reports the two conditions apart. macOS on Intel
  aborted with no output and no crash report; a failing macOS suite now runs
  again under lldb, which prints every thread's frames.
