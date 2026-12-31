with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Pdflib.Cancellation;
with Pdflib.Documents;
with Pdflib.Optional_Content;
--  A document's layers (optional content groups) as the user switches them.
--  The list is read on a worker; switching a layer changes only the choices
--  passed to later page builds, never the document.
package Viewer_Layers is
   --  One entry of the layer list.
   --  @field Layer The group, or 0 for a label.
   --  @field Name Its name, safe UTF-8.
   --  @field Level Its nesting; 0 is the top.
   --  @field On Whether it is shown now (a label: True).
   --  @field Locked Whether the document keeps the user from switching it.
   --  @field Radio Its radio group, in which at most one layer is on, or 0.
   type Summary is record
      Layer : Pdflib.Optional_Content.Layer_Id := 0;
      Name : Ada.Strings.Unbounded.Unbounded_String;
      Level : Natural := 0;
      On : Boolean := True;
      Locked : Boolean := False;
      Radio : Natural := 0;
   end record;
   --  Layers in presentation order.
   package Lists is new Ada.Containers.Vectors (Positive, Summary);
   --  The most entries shown for one document.
   Most_Layers : constant := 256;
   --  The deepest level shown; deeper entries are shown at this level.
   Deepest : constant := 8;
   --  List the document's layers with their initial states.
   --  @param Doc An open document.
   --  @param Cancel Worker cancellation token.
   --  @param Value The entries.
   --  @param Partial Listing failed or was capped.
   procedure Read
     (Doc : Pdflib.Documents.Document; Cancel : Pdflib.Cancellation.Token_Access; Value : out Lists.Vector;
      Partial : out Boolean);
   --  Switch entry Index: every entry of its group takes the new state, and
   --  switching a layer on switches the others of its radio group off.
   --  Labels and locked layers are left as they are.
   --  @param Value The entries.
   --  @param Index The entry.
   --  @param Changed Whether anything changed.
   procedure Toggle (Value : in out Lists.Vector; Index : Positive; Changed : out Boolean)
   with Pre => Index <= Value.Last_Index;
   --  The choices that make a build show the entries' states: one per
   --  group, in listing order, at most Pdflib.Optional_Content.Max_Layer_Choices.
   --  @param Value The entries.
   --  @return The choices.
   function Choices (Value : Lists.Vector) return Pdflib.Optional_Content.Layer_Choices;
end Viewer_Layers;
