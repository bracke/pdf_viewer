with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Ada.Strings.Wide_Wide_Unbounded;
with Pdflib.Cancellation;
with Pdflib.Diagnostics;
with Pdflib.Documents;
with Pdflib.Geometry;
with Pdflib.Optional_Content;
with Pdflib.Search;
with Pdflib.Text;
with Viewer_Document_Files;

--  Bounded page operations run on a session worker.
package Viewer_Text is
   --  Maximum copied UTF-8 bytes including page separators.
   Clipboard_Limit : constant := 262_144;
   --  Operations with separate disclosure gates.
   --  @enum Find Scan one physical page.
   --  @enum Select_Range Return geometry and permitted selection text.
   --  @enum Read_Aloud Return text only for an accessibility request.
   --  @enum Reflow Return one page's text laid out as headings, paragraphs and tables.
   type Operation is (Find, Select_Range, Read_Aloud, Reflow);
   --  Caret or canonical hit location.
   --  @field Page Physical page.
   --  @field Position Caret, or zero or past the text for end of page.
   --  @field Hit Resolve Point instead of Position.
   --  @field Point Canonical hit position.
   --  @field Distance Maximum hit distance.
   type Caret is record
      Page : Positive := 1;
      Position : Natural := 1;
      Hit : Boolean := False;
      Point : Pdflib.Geometry.Point := (0.0, 0.0);
      Distance : Long_Float := 0.0;
   end record;
   --  Inputs shared by keyboard and pointer operations.
   --  @field Kind Worker operation.
   --  @field First Start caret or search page.
   --  @field Last Final caret.
   --  @field Query Search string.
   --  @field Cursor Exact library continuation.
   --  @field Literal Disable case folding and normalization.
   --  @field Words Whole word search.
   --  @field Invisible Include invisible text.
   --  @field Maximum Match limit for the batch.
   type Request is record
      Kind : Operation := Find;
      First, Last : Caret;
      Query : Ada.Strings.Wide_Wide_Unbounded.Unbounded_Wide_Wide_String;
      Cursor : Pdflib.Search.Search_Cursor;
      Literal, Words : Boolean := False;
      Invisible : Boolean := True;
      Maximum : Positive range 1 .. 100 := 100;
   end record;
   --  One result in extraction order.
   --  @field Span Original page and text range.
   --  @field Snippet Optional bounded UTF-8 text.
   type Match is record
      Span : Pdflib.Search.Match;
      Snippet : Ada.Strings.Unbounded.Unbounded_String;
   end record;
   --  Bounded by the requested batch size.
   package Matches is new Ada.Containers.Vectors (Positive, Match);
   --  One oriented cluster.
   --  @field Page Physical page.
   --  @field Box Canonical quad.
   type Region is record
      Page : Positive;
      Box : Pdflib.Text.Quad;
   end record;
   --  At most 4096 cluster quads per selection.
   package Regions is new Ada.Containers.Vectors (Positive, Region);
   --  Result released on cancellation or document replacement.
   --  @field Kind Originating operation.
   --  @field Code Library status.
   --  @field First Resolved anchor.
   --  @field Last Resolved focus.
   --  @field Next Library continuation when truncated.
   --  @field Results Search batch.
   --  @field Boxes Highlight geometry.
   --  @field Content Authorized text only.
   --  @field Partial Incomplete extraction.
   --  @field Fixed Unsafe appearance geometry suppressed.
   --  @field Miss No nearby cluster.
   --  @field Empty No extractable characters.
   --  @field Layout A Reflow page's text as headings, paragraphs and tables, without its pictures.
   type Reply is record
      Kind : Operation := Find;
      Code : Pdflib.Status := Pdflib.Invalid_State;
      First, Last : Caret;
      Next : Pdflib.Search.Search_Cursor;
      Results : Matches.Vector;
      Boxes : Regions.Vector;
      Content : Ada.Strings.Unbounded.Unbounded_String;
      Partial, Fixed, Miss, Empty : Boolean := False;
      Layout : Viewer_Document_Files.Document;
   end record;
   --  Process a request on a leased document.
   --  @param Doc Open document.
   --  @param Item Request with one search page or up to 32 selected pages.
   --  @param Disclose Session authorizes output for this purpose.
   --  @param Cancel Worker token.
   --  @param Value Result.
   --  @param Report Receive worker diagnostics including lazy stream repairs.
   --  @param Layers The tab's layer choices, so text follows the layers shown.
   procedure Run
     (Doc : Pdflib.Documents.Document; Item : Request; Disclose : Boolean;
      Cancel : Pdflib.Cancellation.Token_Access; Value : out Reply;
      Report : access procedure (Log : Pdflib.Diagnostics.Diagnostic_List) := null;
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices);
end Viewer_Text;
