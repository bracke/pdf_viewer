# Distribution and release evidence

Use the exact sibling pins and the two changes described in upstream/README.md.
A successful Linux staging run produces a development package. Qualification
also requires the full report below. No target is currently qualified.

## Linux

Run the development checks in TESTING.md before producing a release-profile
build. Start in a fresh checkout with no generated configuration. Resolve all
three manifests as described in README.md.

```
alr -n build --profiles=*=release
alr -n --chdir=tests build --profiles=*=release
alr -n --chdir=tools build --profiles=*=release
tools/bin/package_release
tools/bin/package_release --check
```

The versioned directory under obj/package contains the prefix installer, the
program, the catalog, the icon, the desktop entry, the UI and URW fonts,
Unicode data and component notices. GLFW, the Vulkan loader, a suitable
Vulkan driver and a working desktop are host requirements. Use the complete
directory. From that directory, for example, on a host where /opt is writable
and an existing directory, run the following commands at the appropriate time.

```
./pdf_viewer_setup --install /opt/pdf-viewer
/opt/pdf-viewer/bin/pdf_viewer /absolute/path/to/document.pdf
./pdf_viewer_setup --uninstall /opt/pdf-viewer
```

Choose a new private prefix under an existing canonical directory. Keep the
original package for removal. Removal checks every member before deleting any,
refuses modified files and leaves unrelated files intact. Do not mix versions
in one prefix. See packaging/linux/README.md for optional Open With discovery.
No registration step changes the system default.

Packaging compares the allowlisted files, rejects unlisted files and links,
regenerates icon bytes in memory for comparison, runs structural UI smoke
checks, installs into a private temporary directory and opens basic.pdf from
outside the installation. It also checks refusal to remove changed files.

## Other native targets

On a matching host with the native release build, use one of the following.
The last argument is a new staging parent. The optional version follows it.

```
alr exec -- tools/bin/package_installers windows-x86_64 obj/windows
alr exec -- tools/bin/package_installers macos-arm64 obj/mac
alr exec -- tools/bin/package_installers macos-x86_64 obj/mac
```

Windows staging uses MSYS2 ldd, strip and Inno Setup. The installer declares
a PDF Open With handler and passes a quoted file path. The Vulkan loader
comes from the driver. On macOS, Homebrew, otool, install_name_tool, codesign
and disk image tools are needed. Project_Tools.Packaging generates the bundle
metadata for com.adobe.pdf and the Alternate handler rank. The reader installs
Glfw.Open_Requests to receive Finder events. The plist in packaging/macos
describes the document association. Check the actual emitted bundle on macOS.

The current automated report targets the Linux prefix package and ELF audit.
Building cross-platform icon files or compiling installer tooling on Linux
does not verify a Windows installer, a macOS disk image or native input.

## Required checks

Run from the root with a working GNATprove installation. The quality checks
use the Ada Quality policy and executables from the sibling projects. Build
pdflib/tools/evidence first for its source-bound gcov writer. The environment
variables ADA_QUALITY, ADA_QUALITY_POLICY, COVERAGE_WRITER, IMPROVE and
QUALITY_MANAGER_DIR can select equivalent absolute paths. The quality database
is temporary. Improve reads the project list and Quality Manager runs doctor.
The tools do not publish work or change the coordinator's schedule.

```
tools/bin/release_report --validate --check >obj/release-report.json
tools/bin/release_check
```

These are alternative entry points to the same full run. Each includes
the two-hour workload and the upstream pdflib release check. The schema-1
report lists every required gate, its evidence and child exit code when
available. Logs are written to obj. Without --validate, extended probes
are unverified. Only a passed status satisfies a gate. Using --check returns
a failure exit for any missing, skipped, failed or unverified requirement.
Inspect both the process status and the complete JSON document.

The report needs a reviewed native test transcript for each of
platform_accessibility, platform_input and file_association plus a separate
pdflib_quality assessment. Keep each original nonempty log as
obj/evidence/ID.log. A reviewer records the exact ID, platform, binary and
log checksums and outcome in obj/evidence/ID.txt, one key=value line per
field, in order, terminated by LF. The keys are id, platform, binary, log
and status. The platform is the report platform. Both checksums use
Project_Tools.Release_Checks.FNV1A64 on the staged executable and transcript
respectively. These checks detect stale files and do not authenticate the
reviewer. Only record passed after verifying the result. Retain the logs
with the release artifacts.

* Open two PDFs through the desktop's Open With command. Check paths with
  spaces and Unicode, tab order, already running instances and unchanged
  default associations. Verify source hashes before and after the test.
* Exercise keyboard, pointer, clipboard, file drop, open dialog, resize,
  high-density output, zoom, password cancellation and close with edits.
  Verify actual page pixels, clean teardown and an unchanged source.
* With the platform screen reader, inspect focus, tab and menu navigation,
  link activation, document and selection text, password masking, denied
  extraction, modal focus and restoration. Record the OS, screen reader
  version, display backend, driver, command and observed result.
* Require pdflib release and quality results for the exact integrated sources.
  Its roadmap records B5 for an older revision and B8 subject to B7.
  Platform evidence from a different commit cannot qualify the integration.
  B7 remains open for publication and native index resolution.

## Check an installed desktop build

From the repository root run `tools/bin/package_installers --verify-installed EXECUTABLE`
with the installed binary path. Use PREFIX/bin/pdf_viewer on Linux,
the installed bin/pdf_viewer.exe on Windows or the app's
Contents/MacOS/pdf_viewer on macOS. This checks desktop entry fields,
registry entries or bundle metadata, the icon and catalog. It runs catalog,
structure, reader and window probes in a temporary directory with a copy
of basic.pdf whose name contains a space and accented letters. It compares
the PDF bytes afterwards. On macOS the window probe passes the sample through
the application delegate's Open URLs handler before rendering. Exit 77 means the live window was unavailable.
The reviewed desktop association, input and assistive technology exercises
above remain required.
