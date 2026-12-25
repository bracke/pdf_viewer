# Viewer entry points

* Pdf_Viewer.Parse decodes the first argument. Run returns a process status.
* Viewer_Sessions.Start creates a controller with the trusted font directory.
  Open returns a session identifier. Poll on the frame thread and inspect the
  resulting snapshot before scheduling page requests.
* Describe requests page geometry and optionally details. Request_Tile and
  Preview return admission status. Their pixels arrive via Poll callbacks.
  Move_View supersedes obsolete work. Never retain a borrowed surface.
* Viewer_Layout computes placements. Viewer_Images.Put retains frame-owned
  images. Retire the session's images when closing a tab.
* Request_Text schedules Viewer_Text queries. Apply authenticated permission
  checks before copying, exporting or publishing results.
* Close retires a session. Drain outstanding completions and call Shutdown
  on every exit path. See tools/src/soak.adb for a complete controller client.

Generate the API reference using [TESTING.md](TESTING.md).
