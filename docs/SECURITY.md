# Local document boundary

The user chooses a PDF through the file picker, an explicit path, a platform
open request, a recent entry or a file drop. Viewer_Sources acquires a regular
file without following a final symlink. It checks descriptor identity and
path metadata during use. Changes invalidate the session. Identity checks
cannot recover old bytes or make a mutable file immutable.

Pdflib owns parsing, PDF security handling, repair and page rendering. The
viewer supplies its installed URW font directory. Embedded actions, scripts,
attachment handling, form submission and external resource retrieval are not
reader operations. No relative URI is resolved. Browser launch requires an
accepted literal address, a presented confirmation frame and a fresh Enter
press. The viewer accepts ASCII web addresses with DNS names and allows
%20 for spaces in the path, query or fragment. Other escapes are rejected.
Hostkit uses a fixed executable and separate arguments on Linux and macOS.
Windows uses the native handler, limited to 259 bytes.
No document bytes form a shell command.

The reader first tries an empty password. The masked field is limited to 127
UTF-8 bytes. Input and queued secrets use explicit clearing. The application
cannot guarantee removal from process copies, swap, crash dumps or system
clipboard history. It never writes passwords as settings or accepts them as
arguments. Permission checks use the authenticated session. Copy, export and
exposing selected text require copy permission. Accessibility has a separate
gate and result. A restricted search can still return on-screen geometry.

Local state is plaintext under a private per-user directory. Automatic
storage for encrypted sources excludes extracted quotes and page labels.
Positions, geometry, recent paths and user notes may be sensitive.
User-selected exports are separate files. The viewer rejects source and
state destinations and asks before replacement. Backups and exported files
are independent of the original PDF. Removing local data cannot remove
system snapshots or previously exported copies.

A diagnostic or an incomplete render is not a claim that the document is
safe or conforms to all parts of the PDF specification. Treat untrusted
files as untrusted even after a successful structural check.
