# Reading scope

The viewer uses the pinned [pdflib](../../pdflib/) public document, page,
display-list, rendering, text, navigation and form APIs. See that revision's
support documentation for parser and decoder limits. A successful strict open
only establishes that pdflib opened the structure without repair. Repaired
documents can be incomplete. The reader can display partial graphics and
reports degraded output. Text order is heuristic and may differ from the
visual layout, especially on multicolumn or scanned pages.

The reader renders static page content and supported annotation appearances.
It exposes outlines, internal destinations, page labels, read-only field values
and annotation information where available. It cannot edit PDFs, validate
signatures, perform OCR or execute embedded content. Browser activation and
protected documents are described in [SECURITY.md](SECURITY.md).

Up to 32 paths can be supplied on the command line. Work is bounded by the
session queues and caches described in [ARCHITECTURE.md](ARCHITECTURE.md).
Selection spans at most 32 pages and 4096 highlighted clusters. Fixed-size
annotation text can be excluded from coordinate-based operations. The
independent ICC probe tests a caller-supplied profile. It does not establish
monitor calibration in a desktop session.
