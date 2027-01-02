with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Pdflib.Annotations;
with Pdflib.Geometry;
with Viewer_Files;
with Viewer_Layout;
with Viewer_Sessions;
with Viewer_Text;

--  Local annotations and reading position for one verified source.
package Viewer_State is
   --  User-owned mark type.
   --  @enum Bookmark Page anchor.
   --  @enum Highlight Selected text geometry.
   --  @enum Note User-authored note.
   --  @enum Ink Freehand strokes.
   --  @enum Rectangle A rectangle outline between two corners.
   --  @enum Ellipse An ellipse inside the rectangle between two corners.
   --  @enum Text_Box User text in the rectangle between two corners.
   --  @enum Line A straight line between two points.
   --  @enum Arrow A straight line with an arrowhead at its second point.
   --  @enum Picture A signature picture filling the rectangle between two corners; Body_Text is its file's path.
   type Mark_Kind is
     (Bookmark, Highlight, Note, Ink, Highlighter, Rectangle, Ellipse, Text_Box, Line, Arrow, Polygon, Stamp, Picture);
   --  Kinds drawn by hand on a page.
   subtype Drawing_Kind is Mark_Kind range Ink .. Picture;
   --  Drawings that follow the pointer as strokes of many points: ink and the wide, see-through highlighter pen.
   subtype Freehand_Kind is Mark_Kind range Ink .. Highlighter;
   --  Points of one stroke in canonical page space.
   package Point_Lists is new Ada.Containers.Vectors (Positive, Pdflib.Geometry.Point, Pdflib.Geometry."=");
   --  Strokes of a drawing.
   package Stroke_Lists is new Ada.Containers.Vectors (Positive, Point_Lists.Vector, Point_Lists."=");
   --  The most strokes in one drawing.
   Most_Strokes : constant := 64;
   --  The most points in all strokes of one drawing.
   Most_Points : constant := 4096;
   --  Local annotation.
   --  @field Id Stable random identifier.
   --  @field Created Creation time in UTC.
   --  @field Modified Last edit time in UTC.
   --  @field Kind Mark type.
   --  @field Page Physical page.
   --  @field Anchor Canonical location.
   --  @field Boxes Per-page highlight geometry.
   --  @field Body_Text User text.
   --  @field Label Optional label from an unencrypted page.
   --  @field Quote Optional unencrypted excerpt.
   --  @field Color Palette slot.
   --  @field Strokes Drawing geometry on Page: ink strokes, one stroke of two opposite corners, or a line's ends.
   --  @field Width A drawing's line width in points.
   --  @field Opacity How opaque a picture is drawn, in percent.
   --  @field Reply_To A note that replies to an earlier note of the same page: that note's Id; spaces for none.
   --  @field Reply_To_Annotation A note that replies to the document's own annotation at this position in its
   --  page's annotation list; 0 for none. A note replies to one at most.
   --  @field State A reply's review status of what it answers (pdflib D91); No_State for an ordinary note.
   --  @field Icon The icon a note shows in copies and comment files (pdflib D93); never Other_Icon.
   type Mark is record
      Id : String (1 .. 32) := [others => ' '];
      Created, Modified : String (1 .. 19) := [others => ' '];
      Kind : Mark_Kind := Bookmark;
      Page : Positive := 1;
      Anchor : Pdflib.Geometry.Point := (0.0, 0.0);
      Boxes : Viewer_Text.Regions.Vector;
      Body_Text, Quote, Label : Ada.Strings.Unbounded.Unbounded_String;
      Color : Natural range 0 .. 5 := 0;
      Strokes : Stroke_Lists.Vector;
      Width : Natural range 1 .. 12 := 2;
      Opacity : Positive range 5 .. 100 := 100;
      Reply_To : String (1 .. 32) := [others => ' '];
      Reply_To_Annotation : Natural := 0;
      State : Pdflib.Annotations.Review_State := Pdflib.Annotations.No_State;
      Icon : Pdflib.Annotations.Note_Icon := Pdflib.Annotations.Comment;
   end record;
   --  Up to 256 marks per digest.
   package Marks is new Ada.Containers.Vectors (Positive, Mark);
   --  Restorable canonical reading location.
   --  @field Page Physical page.
   --  @field Anchor Canonical point at viewport center.
   --  @field Factor Logical zoom.
   --  @field Turn User rotation.
   --  @field Mode Layout index.
   --  @field Fit Sizing index.
   type Position is record
      Page : Positive := 1;
      Anchor : Pdflib.Geometry.Point := (0.0, 0.0);
      Factor : Viewer_Layout.Zoom := 1.0;
      Turn : Viewer_Layout.Rotation := 0;
      Mode : Natural range 0 .. 3 := 0;
      Fit : Natural range 0 .. 2 := 0;
   end record;
   --  A value entered in a form field.
   --  @field Name The field's fully qualified name, UTF-8.
   --  @field Value The entered value, UTF-8: text, an option's export value or a button state.
   type Field_Value is record
      Name, Value : Ada.Strings.Unbounded.Unbounded_String;
   end record;
   --  Entered form values in the order they were first changed.
   package Field_Values is new Ada.Containers.Vectors (Positive, Field_Value);
   --  The most form values kept for one document.
   Most_Fields : constant := 512;
   --  The longest field name or value kept, in bytes.
   Longest_Field : constant := 4096;
   --  A change, made in copies only, to an annotation that is already in the document.
   --  @field Page Its physical page.
   --  @field Position Its place among the page's annotations, as pdflib gives it.
   --  @field Removed Whether copies leave it out.
   --  @field Retexted Whether copies give it Body_Text as its text.
   --  @field Body_Text The new text, UTF-8.
   --  @field Bounds Where it is on the page, in canonical units.
   --  @field Moved Whether copies give it Frame as its rectangle.
   --  @field Frame Where copies put it, in canonical units.
   --  @field Recoloured Whether copies give it the colour of palette slot Color.
   --  @field Color The new colour's palette slot.
   --  @field Retargeted Whether copies send the link to Target_Page, or with Target_Page 0 to URI.
   --  @field Target_Page The page the link goes to, or 0 for URI.
   --  @field URI The web address the link opens, printable ASCII, at most 2048 bytes.
   type Annotation_Change is record
      Page, Position : Positive := 1;
      Removed, Retexted : Boolean := False;
      Body_Text : Ada.Strings.Unbounded.Unbounded_String;
      Bounds : Pdflib.Geometry.Rectangle := ((0.0, 0.0), (0.0, 0.0));
      Moved : Boolean := False;
      Frame : Pdflib.Geometry.Rectangle := ((0.0, 0.0), (0.0, 0.0));
      Recoloured : Boolean := False;
      Color : Natural range 0 .. 5 := 0;
      Retargeted : Boolean := False;
      Target_Page : Natural := 0;
      URI : Ada.Strings.Unbounded.Unbounded_String;
   end record;
   --  Annotation changes in the order they were first made.
   package Annotation_Changes is new Ada.Containers.Vectors (Positive, Annotation_Change);
   --  The most annotation changes kept for one document.
   Most_Changes : constant := 512;
   --  A crop box kept for new PDFs of pages, for a run of pages that share it.
   --  @field First The run's first physical page.
   --  @field Last The run's last physical page.
   --  @field Box The area kept, in the pages' default user space.
   type Page_Crop is record
      First, Last : Positive := 1;
      Box : Pdflib.Geometry.Rectangle := ((0.0, 0.0), (1.0, 1.0));
   end record;
   --  Crop runs in page order, none overlapping.
   package Page_Crops is new Ada.Containers.Vectors (Positive, Page_Crop);
   --  The most crop runs kept for one document.
   Most_Crops : constant := 2_000;
   --  The marks and annotation changes as they were before a change.
   --  @field Entries The marks.
   --  @field Changes The changes to the document's own annotations.
   type History_Step is record
      Entries : Marks.Vector;
      Changes : Annotation_Changes.Vector;
   end record;
   --  Earlier steps, oldest first, for undo and redo.
   package Mark_History is new Ada.Containers.Vectors (Positive, History_Step);
   --  The most mark changes that can be undone.
   Most_Undo : constant := 32;
   --  Shared digest state with revision acknowledgements.
   --  @field Digest Source fingerprint.
   --  @field Pages Physical page count.
   --  @field Repair Repair policy.
   --  @field Rebuilt Page tree recovered.
   --  @field Encrypted Source requires protected-state policy.
   --  @field Place Reading position.
   --  @field Entries Local marks.
   --  @field Fields Entered form values; never kept for encrypted sources.
   --  @field Changes Removed or retexted annotations of the document; never kept for encrypted sources.
   --  @field Crops Crop boxes for new PDFs of pages.
   --  @field Revision Latest in-memory edit.
   --  @field Saved Last successful write.
   --  @field Undo Marks and annotation changes before recent changes, newest last; held in memory only.
   --  @field Redo Marks and annotation changes that undoing left, newest last; held in memory only.
   type Snapshot is record
      Digest : Viewer_Sessions.Fingerprint := [others => ' '];
      Pages : Natural := 0;
      Repair, Rebuilt, Encrypted : Boolean := False;
      Place : Position;
      Entries : Marks.Vector;
      Fields : Field_Values.Vector;
      Changes : Annotation_Changes.Vector;
      Crops : Page_Crops.Vector;
      Revision, Saved : Natural := 0;
      Undo, Redo : Mark_History.Vector;
   end record;
   --  Storage result.
   --  @enum Ready Current state or completed write.
   --  @enum Missing No saved state.
   --  @enum Recovered Restored from last good backup.
   --  @enum Incompatible Different schema or mapping.
   --  @enum Damaged Invalid contents.
   --  @enum Read_Only Lock unavailable.
   --  @enum Conflict Stale revision.
   --  @enum Failed IO or serialization error.
   --  @enum Refused Policy refusal.
   --  @enum Exists Explicit replacement required.
   --  @enum Needs_Password The document opens only with its password, which the write must be given.
   type Outcome is
     (Ready, Missing, Recovered, Incompatible, Damaged, Read_Only, Conflict, Failed, Refused, Exists, Needs_Password);
   --  Derive the storage identity from a document session.
   --  @param Info Authenticated open.
   --  @return Initial state without any extracted text.
   function Initial (Info : Viewer_Sessions.Snapshot) return Snapshot;
   --  Create or update one mark.
   --  @param Value State to edit.
   --  @param Item Mark to add or edit.
   --  @param Index Zero to append, otherwise existing mark index.
   --  @return Whether committed in memory.
   function Put (Value : in out Snapshot; Item : Mark; Index : Natural := 0) return Boolean;
   --  Keep or replace the entered value of one form field.
   --  @param Value State to edit.
   --  @param Name The field's name.
   --  @param Entered The value.
   --  @return Whether committed in memory; False for encrypted sources, invalid UTF-8 or a full list.
   function Put_Field (Value : in out Snapshot; Name, Entered : String) return Boolean;
   --  The change kept for one annotation.
   --  @param Value State to read.
   --  @param Page Its physical page.
   --  @param Position Its place among the page's annotations.
   --  @return Its index in Value.Changes, or 0.
   function Change_Index (Value : Snapshot; Page, Position : Positive) return Natural;
   --  Keep or replace the change to one annotation.
   --  @param Value State to edit.
   --  @param Item The change; one that neither removes nor retexts forgets the annotation's change.
   --  @return Whether committed in memory; False for encrypted sources, invalid UTF-8, text longer
   --  than Longest_Field, bounds that are not finite or a full list.
   function Put_Change (Value : in out Snapshot; Item : Annotation_Change) return Boolean;
   --  Replace the kept crop boxes.
   --  @param Value State to edit.
   --  @param Crops The crop runs, in page order and none overlapping.
   --  @return Whether committed in memory; False for more than Most_Crops runs, runs out of order or beyond
   --  the pages, and boxes that are not finite or smaller than a point either way.
   function Put_Crops (Value : in out Snapshot; Crops : Page_Crops.Vector) return Boolean;
   --  Adds marks, each with a new identity and the time now, as one step to undo; a mark that is not valid,
   --  or one past the document's limit, is left out.
   --  @param Value The document's state.
   --  @param Items The marks to add.
   --  @return How many were added.
   function Put_All (Value : in out Snapshot; Items : Marks.Vector) return Natural;
   --  Remove one mark, and the replies to it and to them.
   --  @param Value State to edit.
   --  @param Index Existing mark.
   procedure Remove (Value : in out Snapshot; Index : Positive);
   --  Remove every mark.
   --  @param Value State to edit.
   procedure Clear_Marks (Value : in out Snapshot);
   --  Put back the marks and annotation changes as they were before the last change, keeping it for Redo.
   --  @param Value State to edit.
   --  @return Whether there was a change to undo.
   function Undo (Value : in out Snapshot) return Boolean;
   --  Make the last undone change again.
   --  @param Value State to edit.
   --  @return Whether there was a change to redo.
   function Redo (Value : in out Snapshot) return Boolean;
   --  Forget the changes that can be undone and redone.
   --  @param Value State to edit.
   procedure Forget_History (Value : in out Snapshot);
   --  Whether a mark's note, label or quote holds Filter, ignoring case, or the words Described gives it, such as
   --  its kind, status and icon in the interface language. Every mark holds an empty filter.
   --  @param Item A mark.
   --  @param Filter UTF-8 text to look for.
   --  @param Described The UTF-8 words naming a mark; null for none.
   --  @return Whether it is found.
   function Matches
     (Item : Mark; Filter : String; Described : access function (Item : Mark) return String := null) return Boolean;
   --  How many marks hold Filter.
   --  @param Entries Marks in order.
   --  @param Filter UTF-8 text to look for.
   --  @param Described The UTF-8 words naming a mark; null for none.
   --  @return The number of matching marks.
   function Listed_Count
     (Entries : Marks.Vector; Filter : String; Described : access function (Item : Mark) return String := null)
      return Natural;
   --  The order of a list of marks: as they are kept, by page, by date with the newest first, or by kind. Each
   --  reply stays under the note it answers, and marks that sort the same keep their kept order.
   type Mark_Order is (As_Kept, By_Page, By_Date, By_Kind);
   --  The index in Entries of the Position-th mark that holds Filter, in the order Order.
   --  @param Entries Marks in order.
   --  @param Filter UTF-8 text to look for.
   --  @param Position Its place among the matching marks.
   --  @param Described The UTF-8 words naming a mark; null for none.
   --  @param Order The order of the matching marks.
   --  @return Its index in Entries.
   function Listed
     (Entries : Marks.Vector; Filter : String; Position : Positive;
      Described : access function (Item : Mark) return String := null; Order : Mark_Order := As_Kept)
      return Positive
     with Pre => Position <= Listed_Count (Entries, Filter, Described);
   --  Record completion without losing newer edits.
   --  @param Value Shared state.
   --  @param Revision Successfully written revision.
   procedure Acknowledge (Value : in out Snapshot; Revision : Natural);
   --  Restore only a compatible source and mapping.
   --  @param Store Private directory.
   --  @param Value Initialized identity and returned state.
   --  @return Restore status.
   function Load (Store : Viewer_Files.Owner; Value : in out Snapshot) return Outcome;
   --  Replace a revision and keep its last valid backup.
   --  @param Store Writer lock.
   --  @param Value Frozen state.
   --  @return Commit result.
   function Save (Store : Viewer_Files.Owner; Value : Snapshot) return Outcome;
   --  Forget this digest without touching the document.
   --  @param Store Writer lock.
   --  @param Value Verified identity.
   --  @return Deletion outcome for private state and backup only.
   function Delete (Store : Viewer_Files.Owner; Value : Snapshot) return Outcome;
   --  Check a user-selected output path: a regular file or a new name outside the private store,
   --  with the extension, that is not the source itself.
   --  @param Store Private directory to protect.
   --  @param Source Original PDF path.
   --  @param Path User-selected output.
   --  @param Extension Required extension without the dot.
   --  @param Replace Explicit overwrite approval.
   --  @return Ready to write, Exists without approval, Refused or Failed.
   function Target
     (Store : Viewer_Files.Owner; Source, Path, Extension : String; Replace : Boolean) return Outcome;
   --  Write a user-authorized export outside the private store.
   --  @param Store Private directory to protect.
   --  @param Value Frozen state.
   --  @param Source Original PDF path.
   --  @param Path User-selected output.
   --  @param Markdown Use escaped Markdown instead of JSON.
   --  @param Replace Explicit overwrite approval.
   --  @param Copy_Allowed Session export authorization.
   --  @return Export result.
   function Export
     (Store : Viewer_Files.Owner; Value : Snapshot; Source, Path : String;
      Markdown, Replace, Copy_Allowed : Boolean) return Outcome;
end Viewer_State;
