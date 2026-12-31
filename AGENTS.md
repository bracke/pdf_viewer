# Working on PDF Viewer

Read pdf_viewer_implementation_plan.md and docs/TASK_STATUS.md before changing phase scope.
Complete the current acceptance checks before starting dependent work. Keep upstream changes
in their owning projects. The application consumes public pdflib interfaces only.

Use Ada 2022 and the pinned Alire toolchain in all three roots. Run GNAT tools through
`alr exec --`. Preserve checks, leading GNATdoc comments and the 120-column Ada limit.
Run the commands in README.md after changing manifests or pins. Use `alr build --validation`
in each root for validation and restore development builds before running tools/bin/check_all.
Report BLOCK and SKIP results separately from passing checks.

Keep document processing off the GUI thread and never persist credentials.
Use share/catalogs/pdf_viewer.catalog for interface text. Keep diagnostic probes in tools/
and synthetic documents in tests/fixtures/. Do not ship test assets or development tools.

## Ada automation

Use Ada 2022 for automation, including builds, tests, fixture generators,
benchmarks, release checks and CI helpers. Do not create, generate, restore
or run scripts. This includes temporary wrappers and inline interpreter
commands. Use the existing compiled tools and pass arguments directly.
If a tool is missing, implement it in Ada and document how to build and
test it. Keep test inputs as data and use compiled helpers for executable
fixtures.
