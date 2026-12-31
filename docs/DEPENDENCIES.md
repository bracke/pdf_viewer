# Development dependency record

Linux x86-64, 24 December 2026. Each sibling used as a pin had a clean tracked working
tree when inspected. Books had local changes including budgets, containers and tests.
Books and Files serve as source references only. The pdflib checkout is newer than the
plan baseline. This table records the versions actually inspected and built.

| Directory | Alire | GPR | Version | Git HEAD | Ownership and surface |
|---|---|---|---|---|---|
| books | books | books.gpr | 0.1.0-dev | 1ab3958a3b4884d279d9d2fde5b2660dffc2af2a | Reference desktop, session and release layout |
| files | files | files.gpr | 0.1.2 | 077d38bc96b4147e6611b2bc64a2b5feca226d51 | Reference File_System.Thumbnails.Try_Write_PDF_Page |
| pdflib | pdflib | pdflib.gpr | 0.1.0-dev | 952425ddae17e22c42118127a515262bdfcb615b | Documents, Security, Pages, Display_Lists, Rendering, Colour_Profiles, Text, Search, Selection, Forms, Annotations, Navigation, Cancellation |
| guikit | guikit | guikit.gpr | 0.1.0-dev | 775fd03abb3e00e0cad71a1e4d6a1ca4b4da38c1 | Draw, Shared_Bytes, Text, Vulkan and Accessibility |
| hostkit | hostkit | hostkit.gpr | 0.2.0-dev | 856df82acf08b7a71491f498726e1e3d97e31167 | Host, Resources, Regular_Files, Descriptors, locks and durability |
| a11ykit | a11y | a11ykit.gpr | 0.1.0-dev | 672e18b2628217574298bb9f086d9dbaf3afe22d | A11y.Nodes and A11y.Text through Guikit |
| messages | messages | messages.gpr | 0.1.0 | 08984eeed9ff7252c36844522d6ec8ca3a31f59a | Runtime.Render and Program_Locale.Detected |
| i18n | i18n | i18n.gpr | 1.1.0 | 7e942449656da48f208d2982eea7b31a7e1fbe73 | Locale and formatting data behind Guikit and messages |
| cryptolib | cryptolib | cryptolib.gpr | 0.1.0-dev | d87521b88c241c11c4dd235b97652283b66e8727 | Native authentication dependency and SHA-256 provider |
| tomllib | tomllib | tomllib.gpr | 0.1.0-dev | e79115f9a823e14435e8bee077cec7fa68f5c1be | Settings serialization |
| jsonlib | jsonlib | jsonlib.gpr | 0.1.0-dev | 24a1b18a7be19bb65725d8114c4f069658ced614 | Document state serialization |
| project_tools | project_tools | project_tools.gpr | 0.1.0 | e10adc26e2ef1ece624a9341f837e29567a21b72 | Processes.Run, Run_Status and Capture for development checks |
| humanize | humanize | humanize.gpr | 0.5.0 | 60c99ebd3d4080e92b8455fba47adc9c50f19fc3 | Formatting through Guikit |
| textrender | textrender | textrender.gpr | 1.1.0 | 3db6a70dff43a1fabcf95c437deeb0f76f0e1dc7 | UI fonts through Guikit and PDF fonts through pdflib |
| shaping | shaping | shaping.gpr | 0.1.0-dev | 0782a6439bef5efb898923f081e8e0f528387086 | Glyphs of joining scripts, such as Hindi and Arabic, through Guikit, 31 December 2026 |
| imagelib | imagelib | imagelib.gpr | 0.1.0-dev | 2593e255a4e527fd4eb313e59b2bd2bf12a30ab6 | TIFF glyphs through pdflib |
| jpeglib | jpeglib | jpeglib.gpr | 0.1.0-dev | 12ce7f18d1fde1ee1394dff018c80ec7745809cf | Native JPEG, JPEG 2000 and JBIG2 through pdflib |
| giflib | giflib | giflib.gpr | 0.1.0-dev | 7dd79761a619c719c89c622e2d913cd95ddd8231 | Native GIF through imagelib |
| zlib | zlib | zlib.gpr | 0.1.0 | c6cee13f1ee50335819f40b6e2936dfaaa3d07c3 | Native Ada compression and decompression |
| httpclient | httpclient | httpclient.gpr | 1.0.0 | 0d453b63b55467fe3de42269fadbb8e3e6354d1c | HTTP and HTTPS for "Check revocation online" only, 26 December 2026; compiles two small C helpers (fsync, an empty QUIC placeholder) |
| truststores | truststores | truststores.gpr | 0.1.0-dev | 90ce36a625ce8687685e0bf98ce279ee0f39c697 | The computer's certificate authorities, 26 December 2026 |
| ssllib | ssllib | ssllib.gpr | 0.1.0-dev | d710181622c34124b637be6a44aa2d39bed3f57d | TLS through httpclient, 26 December 2026 |

## Alire releases

The root and both child manifests constrain gnat_native to 15.2.1, pdflib to ~0.1.0-dev
and zlib to ^0.1.0 with a native sibling pin. Development builds resolve df_vulkan 0.1.0
(df_vulkan.gpr) at d3fac5d7df41b91c5a989edf1f55b6a1162b90ad. The other releases are
archives without Git metadata. The archive hashes below come from Alire resolution.
The compiler package supplies GNATLS 15.2.0. Linux system dependencies resolve to
libglfw3 3.3.10 and libx11 1.8.7. The linker also uses the system Vulkan loader.

* aunit 26.0.0 sha512:b882e96a4b2cbc2d0d3838e14f2c7b6e576d6d7ccf88fe3562b1fbca61a2ebfd4e8b3379dd5c3fb3140949cda69526c8696fe3b7a6c6748fe93f116213276b39
* gnat_native 15.2.1 sha256:4640d4b369833947ab1a156753f4db0ecd44b0f14410b5b2bc2a14df496604bb
* openglada 0.9.0 sha512:4deb7effa92ea06c1fc9595700223b8169a85c15c4caf78221d2cfa95205260b5ba6d132d070b3f25d07549a6c9a8cde3b6405631a7d1ff487af8292c44a10e2
* openglada_glfw 0.9.0 sha512:fc25165caf510898d8c804b0ca4d8f763d49e0bd144ac70a2547f935ee90804b6ea5a1389eee08bb5528546f87eedb5b4e5884360a3a562a57338acea95f0e91

Alire names openglada, openglada_glfw and aunit correspond to opengl.gpr, opengl-glfw.gpr
and aunit.gpr. GNAT Native is a toolchain. The test runner alone uses AUnit. The tool root
adds project_tools. None of the development path pins qualifies as a distribution manifest.

## Adaptation review

* Books.Desktop owns GLFW, window callbacks and frame submission. Viewer_Window keeps this
  ownership and delegates glyph construction to Guikit.Text. Books.Rendering.View has modes,
  toolbar and accessibility state. Its reflow and embedded font logic stays in Books.
* Books.Reader.Session owns navigation and selection. Books.Jobs has a protected cancellation
  flag. PDF work needs pdflib tokens and bounded jobs with generation checks.
* Books.Files uses a private directory, a nonblocking writer lock and durable writes.
  Books.Storage separates Capture from Commit to isolate pending saves. The PDF source
  must first be tied to the exact bytes that produced each reading state.
* Books.Settings stores shortcuts, theme, geometry, locale and recents. Books.Chooser.Browse
  enumerates one directory. Enumeration and storage belong on workers.
* Books tests use Test_Runner_With_Status. The viewer carries failures through both Alire
  actions. Books tools use Project_Tools.Processes to run commands. The viewer currently
  checks the foundation only.
* Files sets the standard font directory before building a list and rendering a thumbnail.
  The viewer probe additionally checks strict completeness and compares rendered pixels.

## Gaps observed at the M0 revisions

Pdflib.Documents.Open_File exposes no token or digest of its held source. Internal.Sources
checks path size on reads. Hostkit.Descriptors.Identity_Of identifies an open object, but a
separate open cannot identify the one pdflib holds. Add a public, bounded, cancellable
fingerprint and consistency check over the actual opened source in pdflib, with descriptor
identity, size and change metadata from Hostkit where needed. Check for replacement and
in-place writes around work. Invalidate jobs and state on mismatch. The small Open_Memory
case can use explicitly budgeted owned bytes. Disable automatic association without verified
identity.

Guikit.Draw.Icon_Command has Clip_Bottom only. Vulkan.Build_Submission scales UVs for that
edge and uses a shared icon atlas with size limits. Atlas_Uploads binds text and icon textures.
Reader tiles require a general Guikit image path with four-edge clipping, bounded upload and
texture budgets, stable identity, correct alpha, overlay order and fence-aware retirement.
Guikit accessibility nodes expose role, bounds, name, description and state. A11y.Text has
range and protected-text concepts. A reading range and selection bridge through Guikit needs
qualification before claiming screen-reader access.

## M1 integration and source policy

The [integration bundles](../upstream/README.md) identify both exact revisions.
No Hostkit change was needed for the tested Linux file operations.

* Viewer_Sources acquires a regular file, rejecting links and unavailable identity
  or revision data. It owns the Hostkit descriptor until the borrowing document
  closes and queries finish. It serializes seek/read pairs and compares the held
  object's identity with the original and the named entry around each read.
  A short read, failed transfer or observed version change invalidates that open
  permanently. Acquire a new file to read a later revision.
* Pdflib.Documents.Open_Source borrows the reader. Source_Current checks the
  version, including at query admission. Fingerprint hashes the raw input with
  SHA-256 in 4096-byte chunks under cancellation and resource limits. A plain
  Open_File cannot supply a verified fingerprint. Callers must check currency
  again before publishing results or associating state. Metadata checks cannot
  guarantee a snapshot against hostile concurrent writes. No state is saved here.
* Guikit.Draw.Image_Quad holds immutable shared straight RGBA8 and separate
  destination and clip rectangles in framebuffer pixels. The atlas accepts up to
  256 images, each at most 2048 by 2048, subject to the 32 MiB atlas limit and
  separate 32 MiB staging limit. A rejected image submission has no partial
  geometry. Placement changes can reuse the same upload. Texture replacement
  uses the existing Vulkan fence path. The headless surface test exercises this path. Desktop behavior remains unverified.
* Guikit now maps document, link and image roles. Native reading ranges,
  selection and screen-reader behavior have no live qualification.
