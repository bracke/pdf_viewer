# Working on PDF Viewer

Read pdf_viewer_implementation_plan.md and docs/TASK_STATUS.md before changing phase scope.
Complete the current acceptance checks before starting dependent work. Keep upstream changes
in their owning projects. The application consumes public pdflib interfaces only.

Use Ada 2022 and the pinned Alire toolchain in all three roots. Run GNAT tools through
`alr exec --`. Preserve checks, leading GNATdoc comments and the 120-column Ada limit.
Run the commands in README.md after changing manifests or pins. Use `alr build --validation`
in each root for validation and restore development builds before running tools/bin/check_all.
Report BLOCK and SKIP results separately from passing checks.

Keep document processing off the GUI thread. Never modify a source PDF, except through the user's
own "Save marks into this PDF" command (user decision 2026-12-26), and never persist credentials.
Use share/catalogs/pdf_viewer.catalog for interface text. Keep diagnostic probes in tools/
and synthetic documents in tests/fixtures/. Do not ship test assets or development tools.
