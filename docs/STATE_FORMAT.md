# Private state, schema 1

The Hostkit configuration directory contains a pdf_viewer directory.
writer.lock serializes writers without blocking another reader. settings.toml
contains width, height, theme, locale, layout mode, the separate_cover,
auto_reload and dark_pages flags, advance_seconds for presentations, source_editor for SyncTeX,
nine primary-modifier digit shortcuts, 26 Alt letter shortcuts and at most twenty recent paths. The parser accepts at most
512 KiB and four nesting levels. Older nine-slot settings load with the
Alt slots unassigned and a separate cover by default. Removing one recent
path or clearing the list also updates the backup.

Each JSON filename is the lowercase 64-character SHA-256 of the original
source bytes followed by .json. The document stores schema, fingerprint,
revision, pages, repair, rebuilt, encrypted and basis. The basis string is
pdflib-canonical-v1. Incompatible state is left untouched. Page numbers
are one-based. Positions use canonical x and y, logical zoom, clockwise
rotation in degrees, mode (single, spread, continuous, continuous facing) and fit (whole,
width, free), with mode and fit numbered from zero.

Each mark has a random hexadecimal id, UTC creation and modification times,
kind, physical page, canonical position, color index and note. Colors 0 through 3 are amber,
green, blue and pink. The selection overlay has its own temporary tint. A quad is
a nine-element array of page followed by four x,y pairs in pdflib corner
order. Unencrypted records may contain a bounded quote and label. No text
search is used to relocate geometry. Limits are 256 marks, 8192 quads,
4096 UTF-8 bytes per note, 512 bytes per quote and 4 MiB per JSON file.

Saves use a private random temporary in the destination directory. A .bak
file keeps the preceding valid state. A malformed primary may recover from
a valid backup. A future schema is not downgraded. Save acknowledgements
are scoped to a revision. On failure R retries, Esc cancels closing and D
discards only the failed save. Other documents keep their pending edits. Deleting reading state removes both files and
suspends further automatic saves for that slot in the running reader.
