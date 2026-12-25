with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Pdflib.Cancellation;
with Pdflib.Documents;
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
   type Kind is (Outline, Link, Annotation, Field, Information);
   --  Sanitized display row.
   --  @field Category Sidebar group.
   --  @field Caption User-visible inert title.
   --  @field Level One-based outline depth.
   --  @field Bounds Page-local canonical hit box.
   --  @field Target Validated destination or inert descriptor.
   --  @field Withheld Protected field.
   type Row is record
      Category : Kind := Information;
      Caption : Ada.Strings.Unbounded.Unbounded_String;
      Level : Positive := 1;
      Bounds : Pdflib.Geometry.Rectangle;
      Target : Pdflib.Navigation.Link_Target;
      Withheld : Boolean := False;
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
