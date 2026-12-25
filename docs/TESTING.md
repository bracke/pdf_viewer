# Verification

Follow README.md to resolve all three roots. Run from the viewer checkout.
The sibling fixtures and fonts are identified in tests/fixtures/MANIFEST.md.
Use a private working tree for instrumentation and stress runs.

```
alr -n build --validation
alr -n --chdir=tests build --validation
alr -n --chdir=tools build --validation
alr -n build
alr -n --chdir=tests test
alr -n --chdir=tools build
tools/bin/check_all
tools/bin/check_coverage
alr -n exec -- gnatprove -Ppdf_viewer_spark.gpr --mode=flow --report=all
alr -n exec -- gnatprove -Ppdf_viewer_spark.gpr --mode=prove --checks-as-errors=on
alr -n exec -- gnatdoc -Ppdf_viewer.gpr --style leading --generate public --backend html --warnings -O obj/pdf_viewer-api
tools/bin/soak 7200
```

The coverage driver sets development profiles for the viewer and tests,
clears old counters in obj/coverage and collects gcov data there. Release and
validation objects are kept separate. Inspect obj/coverage-units.txt
and the reported fraction of viewer source lines. Rebuild normally before packaging.
Keep the long stress log separate from the three-second development run.
A completed log ends in PASS soak. The test reopens the same source, compares its
digest, cancels superseded render requests while rotating and zooming, searches,
then checks that workers, queued work, tile and preview reservations and library
charges return to zero. The peak reported in this test measures library charges,
not resident process or driver memory.

Corpus_Checks compares pixels and reading order for seven frozen pages. The strict
and repair sweeps exercise structure and fuzz regressions with per-drain deadlines.
Probe_PDF checks the independent JPX and JBIG2 fixtures. Do not refresh expected
images from an unreviewed viewer run. The two synthetic viewer fixtures are
checked byte for byte by tools/bin/make_fixture --check.

Use VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation with a validation layer
installation for the Vulkan run. An exit of 77 from a presentation test means
its prerequisite was unavailable. A headless surface cannot verify OS input,
desktop file opening, native assistive technology or physical presentation.

The keyboard and pointer workflow uses a filename with a space and a UTF-8
accent. It verifies 133% custom zoom, a 125% preset, the 100% shortcut,
spread navigation with both cover settings, filtered lists, selection,
clipboard edits, result activation and removal of one recent path.
The accessibility workflow reassigns search from a digit to Alt+A and checks
the focused field and its current value. These tests use injected events
and a private clipboard. Follow RELEASE.md for native desktop checks.

The layout test checks four adjacent highlight colors in one tile and the
transparent space between quads. Desktop playback drops a second PDF during
page entry and checks that the original tab keeps focus until Enter.
