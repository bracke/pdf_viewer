with Ada.Strings.Unbounded;
with Pdflib.Annotations;
with Viewer_Files;
with Viewer_State;

--  A summary of a document's comments (pdflib SPECIFICATION D92): for each page with comments, a heading and
--  each comment with its kind, author, date and text, replies and review statuses set in under what they answer;
--  the document's own comments first, then the local marks. Alone, or with the summary of each page after it.
--  The source is never written; the new file goes through the same path checks as the other exports.
package Viewer_Comment_Summary is

   --  The name of each kind of the document's annotations.
   type Kind_Names is array (Pdflib.Annotations.Annotation_Kind) of Ada.Strings.Unbounded.Unbounded_String;
   --  The name of each kind of local mark.
   type Mark_Names is array (Viewer_State.Mark_Kind) of Ada.Strings.Unbounded.Unbounded_String;
   --  The name of each review status.
   type State_Names is array (Pdflib.Annotations.Review_State) of Ada.Strings.Unbounded.Unbounded_String;

   --  The interface texts a summary is written in, from the catalog.
   --  @field Title The summary's title, before the document's name.
   --  @field Page The word before a page's number.
   --  @field Empty What the summary says when there are no comments.
   --  @field Kinds The names of the document's annotations.
   --  @field Marks The names of the local marks.
   --  @field States The names of the review statuses.
   type Words is record
      Title, Page, Empty : Ada.Strings.Unbounded.Unbounded_String;
      Kinds : Kind_Names;
      Marks : Mark_Names;
      States : State_Names;
   end record;

   --  Writes a summary of the comments of Source and of Value's marks to Path.
   --  @param Store Private directory to protect.
   --  @param Value The document's state: its marks, and the changes to its own comments.
   --  @param Source The document's path.
   --  @param Path Where the summary goes.
   --  @param Fonts The standard font directory.
   --  @param Font_File A TrueType font for letters Helvetica lacks; empty for Helvetica.
   --  @param Names The texts to write it in.
   --  @param With_Pages Whether each page comes first, then the summary of its comments on pages of their own.
   --  @param Replace Whether an existing file may be replaced.
   --  @param Count Receives the comments summarised.
   --  @return Ready; Refused for an encrypted document without its password, or one too large; otherwise as for
   --  the other exports.
   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path, Fonts, Font_File : String;
      Names : Words; With_Pages, Replace : Boolean; Count : out Natural) return Viewer_State.Outcome;

end Viewer_Comment_Summary;
