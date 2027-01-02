with Ada.Containers.Indefinite_Ordered_Sets;
with Pdflib.Annotation_Copies;
with Pdflib.Contexts;
with Pdflib.Documents;
with Pdflib.Optional_Content;
with Pdflib.Security;
with Viewer_Files;
with Viewer_Sessions;
with Viewer_Sources;
with Viewer_State;
--  Save a new copy of the PDF with the local highlights and notes added as PDF
--  annotations. The source PDF is never written: pdflib hands over its bytes and
--  one appended update, and the copy goes to a user-selected path through the
--  same checks as other exports.
package Viewer_Copies is
   --  Stamp texts, UTF-8.
   package Text_Sets is new Ada.Containers.Indefinite_Ordered_Sets (String);
   --  Name stamps whose text is one of Texts, such as each language's default stamp text, as the standard
   --  Approved stamp in copies. Set once the catalog is loaded; copies made in the background read it.
   --  @param Texts The texts.
   procedure Name_Approved (Texts : Text_Sets.Set);
   --  A picture mark's file could not be read when a copy was written: it is gone, unreadable or too large.
   Picture_Missing : exception;
   --  The marks as annotations: one highlight for each page a highlight covers and
   --  one note for each note. Bookmarks have no annotation.
   --  @param Value Local state.
   --  @return Annotations in mark order.
   --  @exception Picture_Missing A picture mark's file cannot be read; its picture is read here.
   function Markups (Value : Viewer_State.Snapshot) return Pdflib.Annotation_Copies.Markup_Vectors.Vector;
   --  The tab's changes to annotations already in the document, as a copy with marks writes them.
   --  @param Value Local state.
   --  @return The changes.
   function Edits (Value : Viewer_State.Snapshot) return Pdflib.Annotation_Copies.Edit_Vectors.Vector;
   --  A password held from the moment the user enters it until a write takes it, and never anywhere else.
   --  It is wiped when taken or dropped.
   protected type Key_Holder is
      --  Hold From's text, clearing From; any key held before is wiped.
      --  @param From The entry.
      procedure Hold (From : in out Viewer_Sessions.Secret);
      --  Move the held text into Into, if there is one.
      --  @param Into Receives the key.
      --  @param Found Whether one was held.
      procedure Take (Into : in out Viewer_Sessions.Secret; Found : out Boolean);
      --  Wipe the held key.
      procedure Drop;
      --  Whether a key is held.
      --  @return True when one is.
      function Is_Held return Boolean;
   private
      --  The key.
      Key : Viewer_Sessions.Secret;
      --  Whether Key holds one.
      Held : Boolean := False;
   end Key_Holder;
   --  The password a write from an encrypted document opens it with.
   Save_Key : Key_Holder;
   --  The password of an encrypted document to sign, Save_Key then holding the key bundle's.
   Document_Key : Key_Holder;
   --  For a copy with new passwords, the password that opens it.
   New_Key : Key_Holder;
   --  For a copy with new passwords, the password that changes its permissions; none for the opening one.
   New_Owner_Key : Key_Holder;
   --  What a write from an encrypted document changes, as its permissions name it.
   --  @enum Nothing A copy that changes nothing, such as a smaller one.
   --  @enum Assemble Pages left out, added, turned or reordered.
   --  @enum Modify The contents changed.
   --  @enum Fill_Forms A signature added.
   --  @enum Protection The copy's passwords and permissions changed, which only owner access allows.
   type Change is (Nothing, Assemble, Modify, Fill_Forms, Protection);
   --  Whether Doc lets a write make Kind of change: it is not encrypted, it was opened with owner access, or
   --  its permissions allow it (ISO 32000-2 Table 22: Modify allows assembling, Annotate allows signing).
   --  @param Doc An open document.
   --  @param Kind The change.
   --  @return True when allowed.
   function May (Doc : Pdflib.Documents.Document; Kind : Change) return Boolean;
   --  The folder of the bundled URW base 35 fonts: beside the program, else under the working directory or its
   --  parent, as the tests run; "" when none is there.
   --  @return The folder.
   function Standard_Fonts return String;

   --  May for a document whose encryption is Info.
   --  @param Info Its encryption.
   --  @param Kind The change.
   --  @return True when allowed.
   function May (Info : Pdflib.Security.Security_Info; Kind : Change) return Boolean;
   --  Open a source as pdflib reads it and check that it is still the file whose
   --  fingerprint the state holds. The document is given the bundled standard fonts (Standard_Fonts), as the
   --  window's documents are, so pages in Helvetica, Times and the other base fonts draw as they do on screen.
   --  @param Source Original PDF path; a link is refused.
   --  @param Digest Expected fingerprint in hexadecimal.
   --  @param Input Receives the open file.
   --  @param Library Receives the context.
   --  @param Doc Receives the document.
   --  @param Outcome Ready, Refused (unreadable, encrypted or another file), Needs_Password (with Unlock,
   --  when the empty password and any held key do not open it) or Failed.
   --  @param Repair Repair the file as pdflib would when opening it for reading.
   --  @param Unlock Open an encrypted file with the empty password, or with the key Save_Key holds.
   --  @param Key With Unlock, the password to use instead of Save_Key's; the caller keeps and wipes it.
   --  @param Lock With Unlock, receives the protection a new document written from an encrypted one keeps:
   --  the password it opened with, its permissions, and as its owner password the same one when it opened
   --  with owner access, else a random one nobody knows, so whoever opens the copy can do what they could.
   --  Cleared for a document that is not encrypted, or one with owner access and no password. Failed when
   --  no random bytes can be had.
   procedure Open
     (Source : String; Digest : Viewer_Sessions.Fingerprint; Input : aliased in out Viewer_Sources.File;
      Library : in out Pdflib.Contexts.Context; Doc : in out Pdflib.Documents.Document;
      Outcome : out Viewer_State.Outcome; Repair : Boolean := False; Unlock : Boolean := False;
      Key : access constant Viewer_Sessions.Secret := null; Lock : access Pdflib.Security.Protection := null);
   --  Whether the state has anything a copy with marks would add.
   --  @param Value The document's state.
   --  @param Fills Field values entered in the tab.
   --  @return True for a mark with an annotation, a field value or an annotation change.
   function Has_Marks
     (Value : Viewer_State.Snapshot; Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector) return Boolean;
   --  Write the copy with marks to a path the program chose, such as a temporary file for printing,
   --  without the checks a user-selected path gets.
   --  @param Value The document's state.
   --  @param Source Original PDF path.
   --  @param Path Where to write; replaced if present.
   --  @param Fills Field values entered in the tab.
   --  @param Key The password, as for Open.
   --  @param Marks Whether the marks, field values and annotation changes go in; without them only the layers
   --  change.
   --  @param Layers The layers switched in the tab, which the copy starts with (pdflib D72).
   --  @return Ready, Needs_Password, Refused or Failed, as for Save.
   function Write_Copy
     (Value : Viewer_State.Snapshot; Source, Path : String; Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector;
      Key : access constant Viewer_Sessions.Secret := null; Marks : Boolean := True;
      Layers : Pdflib.Optional_Content.Layer_Choices := Pdflib.Optional_Content.No_Layer_Choices)
      return Viewer_State.Outcome;
   --  Write the copy.
   --  @param Store Private directory to protect.
   --  @param Value Frozen state of the document.
   --  @param Source Original PDF path.
   --  @param Path User-selected output ending in .pdf.
   --  @param Replace Explicit overwrite approval.
   --  @param Permitted Session export authorization.
   --  @param Fills Form field values entered in the tab.
   --  @return Ready, Exists without approval, Needs_Password for an encrypted document that only opens
   --  with its password, Refused (path, permission, no highlight, note or field value, a field value or
   --  a repair pdflib refuses, or a source that is no longer the same file) or Failed.
   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path : String;
      Replace, Permitted : Boolean;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector := Pdflib.Annotation_Copies.Fill_Vectors.Empty_Vector)
      return Viewer_State.Outcome;
   --  Writes the marks, filled-in fields and annotation changes into Source itself, replacing it through a new
   --  file beside it that keeps its permission bits (user decision 2026-12-26); no backup is kept.
   --  @param Value The document's state; its fingerprint must still match Source.
   --  @param Source The open document's path, a regular file and not a link.
   --  @param Permitted Whether the document's permissions allow the copy.
   --  @param Fills Field values to write.
   --  @return Ready when replaced; Needs_Password as for Save; Refused for nothing to write, a changed or
   --  unsuitable source; Failed otherwise, the source then unchanged.
   function Save_In_Place
     (Value : Viewer_State.Snapshot; Source : String; Permitted : Boolean;
      Fills : Pdflib.Annotation_Copies.Fill_Vectors.Vector) return Viewer_State.Outcome;

end Viewer_Copies;
