# Contributor map

Read AGENTS.md and TASK_STATUS.md first. Work in the owning library for PDF
semantics, platform primitives or reusable GPU features. See DEPENDENCIES.md
and upstream/README.md for the exact development sources.

Start from pdf_viewer_main.adb for the CLI and viewer_desktop-show.adb for
the interactive frame loop. Keep callbacks bounded and move file work to the
workers. Pair a new request with cancellation, stale completion and shutdown
tests. Add interface strings in all three catalogs in the shared catalog file.
Check permissions at the operation boundary. Never log document text or secrets.

Follow TESTING.md. Record the platform and any unavailable checks in TASK_STATUS.md.
