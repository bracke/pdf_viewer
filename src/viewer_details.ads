with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Ada.Strings.Wide_Wide_Unbounded;
with Pdflib.Annotations;
with Pdflib.Cancellation;
with Pdflib.Documents;
with Pdflib.Forms;
with Pdflib.Geometry;
with Pdflib.Navigation;

--  Bounded, inert descriptions of PDF navigation and metadata.
package Viewer_Details is
   --  Sidebar row categories.
   --  @enum Outline Hierarchical navigation entry.
   --  @enum Link Page annotation with a possible target.
   --  @enum Annotation Read-only annotation description.
   --  @enum Field Read-only form field.
   --  @enum Information Document property.
   --  @enum Widget A form field widget on the page that can be filled in.
   --  @enum Signature A checked digital signature of the document.
   --  @enum Attachment An attached file.
   --  @enum Media A sound or video of the document.
   --  @enum Layer A layer of the document, which the user can show or hide.
   type Kind is (Outline, Link, Annotation, Field, Information, Widget, Signature, Attachment, Media, Layer);
   --  Sanitized display row.
   --  @field Category Sidebar group.
   --  @field Caption User-visible inert title.
   --  @field Level One-based outline depth.
   --  @field Bounds Page-local canonical hit box.
   --  @field Target Validated destination or inert descriptor.
   --  @field Withheld Protected field.
   --  @field Field_Name A widget's or a field's fully qualified field name, exact UTF-8.
   --  @field Form_Kind A widget's field type.
   --  @field Flags A widget's field flags.
   --  @field On_State A button widget's state other than Off, UTF-8.
   --  @field State A button's current state, or a field's current value, exact UTF-8.
   --  @field Choices A choice field's options, each the export value, a tab, the shown text and a line feed.
   --  @field Max_Length A text field's longest value in characters, 0 for no limit.
   --  @field File An attachment's index for reading, 0 when it cannot be saved.
   --  @field File_Page The page whose annotation shows an attachment at Bounds, else 0.
   --  @field Position An annotation's place among the page's annotations when copies can change it, else 0.
   --  @field Locked The annotation must not be removed.
   --  @field Locked_Text The annotation's text must not change.
   --  @field Recolourable The annotation is of a kind whose colour copies can change.
   --  @field Full_Text The annotation's whole text, exact UTF-8, when it is at most 4096 bytes; an attachment's
   --  whole name, exact UTF-8.
   --  @field Removable An attachment in the document's own list of files, which a copy can leave out.
   --  @field Clip A sound or video's position in the tab's media, else 0.
   --  @field Author An annotation's author (/T), UTF-8, for the comment filter.
   --  @field Note_Kind An annotation's kind.
   --  @field Review The review status an annotation that is a reply gives (pdflib D91).
   --  @field Modified An annotation's /M date in UTC as YYYY-MM-DD HH:MM:SS, for sorting; blank when it has none.
   type Row is record
      Category : Kind := Information;
      Caption : Ada.Strings.Unbounded.Unbounded_String;
      Level : Positive := 1;
      Bounds : Pdflib.Geometry.Rectangle;
      Target : Pdflib.Navigation.Link_Target;
      Withheld : Boolean := False;
      Field_Name : Ada.Strings.Unbounded.Unbounded_String;
      Form_Kind : Pdflib.Forms.Field_Kind := Pdflib.Forms.No_Type;
      Flags : Long_Long_Integer := 0;
      On_State : Ada.Strings.Unbounded.Unbounded_String;
      State : Ada.Strings.Unbounded.Unbounded_String;
      Choices : Ada.Strings.Unbounded.Unbounded_String;
      Max_Length : Natural := 0;
      File, File_Page : Natural := 0;
      Position : Natural := 0;
      Locked, Locked_Text : Boolean := False;
      Recolourable : Boolean := False;
      Full_Text : Ada.Strings.Unbounded.Unbounded_String;
      Removable : Boolean := False;
      Clip : Natural := 0;
      Author : Ada.Strings.Unbounded.Unbounded_String;
      Note_Kind : Pdflib.Annotations.Annotation_Kind := Pdflib.Annotations.Other_Kind;
      Review : Pdflib.Annotations.Review_State := Pdflib.Annotations.No_State;
      Modified : String (1 .. 19) := [others => ' '];
   end record;
   --  Reader-owned row storage.
   package Rows is new Ada.Containers.Vectors (Positive, Row);
   --  Worker result for one physical page.
   --  @field Page One-based physical index.
   --  @field Label Optional display label.
   --  @field Entries Capped rows.
   --  @field Partial One or more sections failed or exceeded a cap.
   --  @field Inert_Activity Active features were ignored.
   --  @field Version Effective PDF version.
   type Panel is record
      Page : Natural := 0;
      Label : Ada.Strings.Unbounded.Unbounded_String;
      Entries : Rows.Vector;
      Partial, Inert_Activity : Boolean := False;
      Version : Ada.Strings.Unbounded.Unbounded_String;
   end record;
   --  Document text made safe to show: at most 160 characters, control and bidirectional
   --  override characters replaced by spaces.
   --  @param Input Text from the document.
   --  @return UTF-8 text.
   function Safe (Input : Ada.Strings.Wide_Wide_Unbounded.Unbounded_Wide_Wide_String)
     return Ada.Strings.Unbounded.Unbounded_String;
   --  Check an unambiguous ASCII web target before display or confirmation.
   --  @param URI Absolute, literal URI.
   --  @return True for an accepted HTTP or HTTPS address.
   function Web (URI : String) return Boolean;
   --  Fetch public document descriptions without executing actions.
   --  @param Doc Open document.
   --  @param Page Physical page.
   --  @param Cancel Worker cancellation token.
   --  @param Value Bounded result.
   procedure Read
     (Doc : Pdflib.Documents.Document; Page : Positive; Cancel : Pdflib.Cancellation.Token_Access; Value : out Panel);
end Viewer_Details;
