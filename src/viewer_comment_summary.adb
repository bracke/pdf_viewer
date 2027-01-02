with Interfaces;
with Ada.Containers.Vectors;
with Ada.Directories;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Ada.Strings.Wide_Wide_Unbounded;
with Hostkit.Fs;
with Pdflib.Contexts;
with Pdflib.Diagnostics;
with Pdflib.Documents;
with Pdflib.Limits;
with Pdflib.Metadata;
with Pdflib.Page_Copies;
with Pdflib.Pages;
with Pdflib.Security;
with Pdflib.Text_Documents;
with Viewer_Copies;
with Viewer_Sources;

package body Viewer_Comment_Summary is

   package Local renames Viewer_State;
   package TD renames Pdflib.Text_Documents;
   package PA renames Pdflib.Annotations;
   package UTF renames Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
   use Ada.Strings.Unbounded;
   use Ada.Strings.Wide_Wide_Unbounded;
   use type Pdflib.Status;
   use type Local.Outcome;
   use type Local.Mark_Kind;
   use type PA.Annotation_Kind;
   use type PA.Review_State;

   package Byte_Vectors is new Ada.Containers.Vectors (Positive, Pdflib.Byte, Interfaces."=");

   --  UTF-8 text as characters; text that is not UTF-8 is shown as a question mark.
   function Wide (Text : String) return Wide_Wide_String is
   begin
      return UTF.Decode (Text);
   exception
      when Ada.Strings.UTF_Encoding.Encoding_Error =>  --  AQ: stored text is checked, but a summary never fails on it.
         return "?";
   end Wide;

   function Wide (Text : Unbounded_String) return Wide_Wide_String is (Wide (To_String (Text)));

   function Image (N : Natural) return Wide_Wide_String is
     (Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String
        (Ada.Strings.Wide_Wide_Unbounded.Trim (To_Unbounded_Wide_Wide_String (N'Wide_Wide_Image), Ada.Strings.Left)));

   --  Two digits.
   function Two (N : Natural) return Wide_Wide_String is ((if N < 10 then "0" else "") & Image (N));

   --  Whether an annotation is a comment, rather than a link, a pop-up or a form field.
   function Is_Comment (K : PA.Annotation_Kind) return Boolean is (K not in PA.Link | PA.Popup | PA.Widget);

   function Save
     (Store : Viewer_Files.Owner; Value : Viewer_State.Snapshot; Source, Path, Fonts, Font_File : String;
      Names : Words; With_Pages, Replace : Boolean; Count : out Natural) return Viewer_State.Outcome
   is
      Check : Local.Outcome;
   begin
      Count := 0;
      Check := Local.Target (Store, Source, Path, "pdf", Replace);
      if Check /= Local.Ready then
         return Check;
      end if;
      declare
         Input    : aliased Viewer_Sources.File;
         Library  : Pdflib.Contexts.Context;
         Doc      : Pdflib.Documents.Document;
         Summary  : Pdflib.Documents.Document;
         Written  : Pdflib.Status := Pdflib.Success;
         Ignored  : Pdflib.Status;
         Present  : constant Boolean := not Hostkit.Fs.Entry_Is_Absent (Path);
         Lock     : aliased Pdflib.Security.Protection;
         Blocks   : TD.Block_Vectors.Vector;
         Starts   : TD.Page_Vectors.Vector;
         Bytes    : Byte_Vectors.Vector;
         Choices  : Pdflib.Page_Copies.Choice_Vectors.Vector;
         --  For each page, the block of its heading, 0 when it has no comments.
         type Head_Array is array (Positive range <>) of Natural;

         procedure Add (Text : Wide_Wide_String; Kind : TD.Style := TD.Paragraph; New_Page : Boolean := False) is
         begin
            Blocks.Append (TD.Block'(Text => To_Unbounded_Wide_Wide_String (Text), Kind => Kind, New_Page => New_Page));
         end Add;

         --  A comment: what it is, then by whom and when, then its text on the lines after.
         procedure Add_Item (Head, Author, Date, Contents : Wide_Wide_String; Depth : Natural) is
            Line : Unbounded_Wide_Wide_String := To_Unbounded_Wide_Wide_String (Head);
         begin
            if Author /= "" then
               Append (Line, " · " & Author);
            end if;
            if Date /= "" then
               Append (Line, " · " & Date);
            end if;
            if Contents /= "" then
               Append (Line, Wide_Wide_Character'Val (10) & Contents);
            end if;
            Add (To_Wide_Wide_String (Line), (if Depth > 0 then TD.Indented else TD.Paragraph));
            Count := Count + 1;
         end Add_Item;

         function Date_Of (D : Pdflib.Metadata.Date_Value) return Wide_Wide_String is
           (if D.Present and then D.Valid then Image (D.Year) & "-" & Two (D.Month) & "-" & Two (D.Day) else "");

         --  The comments of page P: the document's own, each followed by its replies, then the marks made here.
         procedure Add_Page (P : Positive; Heads : in out Head_Array) is
            List : PA.Annotation_List;
            Messages : Pdflib.Diagnostics.Diagnostic_List;
            Result : Pdflib.Status;
            First : constant Positive := Natural (Blocks.Length) + 1;
            Heading : constant Wide_Wide_String := Wide (Names.Page) & " " & Image (P);
         begin
            PA.Get_Annotations (Doc, P, List, Messages, Result);
            Add (Heading, TD.Heading, New_Page => With_Pages);
            if Result = Pdflib.Success then
               declare
                  Done : array (1 .. List.Length) of Boolean := [others => False];
                  function Kept (K : Positive) return Boolean is
                    (Is_Comment (List.Element (K).Kind)
                     and then not (Local.Change_Index (Value, P, K) > 0
                                   and then Value.Changes (Local.Change_Index (Value, P, K)).Removed));
                  procedure Put_Thread (K : Positive; Depth : Natural) is
                     A : constant PA.Annotation_Info := List.Element (K);
                     Change : constant Natural := Local.Change_Index (Value, P, K);
                     Text : constant Wide_Wide_String :=
                       (if Change > 0 and then Value.Changes (Change).Retexted
                        then Wide (Value.Changes (Change).Body_Text) else To_Wide_Wide_String (A.Contents.Text));
                  begin
                     Done (K) := True;
                     Add_Item ((if A.State /= PA.No_State then Wide (Names.States (A.State))
                                else Wide (Names.Kinds (A.Kind))),
                               To_Wide_Wide_String (A.Author.Text), Date_Of (A.Modified),
                               (if A.State /= PA.No_State then "" else Text), Depth);
                     for J in 1 .. List.Length loop
                        if not Done (J) and then Kept (J) and then List.Element (J).Reply_To = K then
                           Put_Thread (J, Depth + 1);
                        end if;
                     end loop;
                  end Put_Thread;
               begin
                  for K in 1 .. List.Length loop
                     if not Done (K) and then Kept (K)
                       and then (List.Element (K).Reply_To = 0 or else not Kept (List.Element (K).Reply_To))
                     then
                        Put_Thread (K, 0);
                     end if;
                  end loop;
                  --  Replies whose thread answers nothing kept, such as two answering each other.
                  for K in 1 .. List.Length loop
                     if not Done (K) and then Kept (K) then
                        Put_Thread (K, 0);
                     end if;
                  end loop;
               end;
            end if;
            for M of Value.Entries loop
               if M.Page = P and then M.Kind /= Local.Bookmark then
                  declare
                     Reply : constant Boolean := M.Reply_To /= [1 .. 32 => ' '] or else M.Reply_To_Annotation > 0;
                     Text : Unbounded_Wide_Wide_String := To_Unbounded_Wide_Wide_String (Wide (M.Body_Text));
                  begin
                     if Length (M.Quote) > 0 then
                        Append (Text, (if Length (Text) > 0 then [1 => Wide_Wide_Character'Val (10)] else "")
                                & "“" & Wide (M.Quote) & "”");
                     end if;
                     Add_Item ((if M.State /= PA.No_State then Wide (Names.States (M.State))
                                else Wide (Names.Marks (M.Kind))),
                               "", (if M.Modified (1) = ' ' then "" else Wide (M.Modified (1 .. 10))),
                               (if M.State /= PA.No_State then "" else To_Wide_Wide_String (Text)),
                               (if Reply then 1 else 0));
                  end;
               end if;
            end loop;
            if Natural (Blocks.Length) = First then
               --  Only the heading: the page has no comments.
               Blocks.Delete_Last;
            else
               Heads (P) := First;
            end if;
         end Add_Page;

         procedure Collect (Data : Pdflib.Byte_Array) is
         begin
            for B of Data loop
               Bytes.Append (B);
            end loop;
         end Collect;

         procedure Fill (Put : not null access procedure (Data : String); Ok : out Boolean) is
            procedure Emit (Data : Pdflib.Byte_Array) is
               Text : String (1 .. Data'Length);
            begin
               for I in Text'Range loop
                  Text (I) := Character'Val (Data (Data'First + I - 1));
               end loop;
               Put (Text);
            end Emit;
         begin
            Pdflib.Page_Copies.Write (Doc, Summary, Choices, Emit'Access, Written, Protect => Lock'Access);
            Ok := Written = Pdflib.Success;
         end Fill;

         Title : constant Wide_Wide_String := Wide (Names.Title) & " " & Wide (Ada.Directories.Simple_Name (Source));
      begin
         Viewer_Copies.Open (Source, Value.Digest, Input, Library, Doc, Check, Repair => Value.Repair, Unlock => True,
                             Lock => Lock'Access);
         if Check /= Local.Ready then
            return Check;
         end if;
         Doc.Set_Standard_Font_Directory (Fonts, Ignored);
         declare
            Last : constant Natural := Pdflib.Pages.Count (Doc);
            Heads : Head_Array (1 .. Last) := [others => 0];
         begin
            if not With_Pages then
               Add (Title, TD.Heading);
            end if;
            for P in 1 .. Last loop
               Add_Page (P, Heads);
            end loop;
            if Count = 0 then
               Blocks.Clear;
               Add (Title, TD.Heading);
               Add (Wide (Names.Empty));
            end if;
            TD.Write (Library, Blocks, Collect'Access, Starts, Written, Font_File => Font_File, Title => Title);
            if Written /= Pdflib.Success then
               return (if Written in Pdflib.Unsupported_Feature | Pdflib.Resource_Limit_Exceeded then Local.Refused
                       else Local.Failed);
            end if;
            Pdflib.Documents.Open_Memory (Summary, [for B of Bytes => B], Pdflib.Limits.Default_Profile, Written,
                                          Repair => False);
            Bytes.Clear;
            if Written /= Pdflib.Success then
               return Local.Failed;
            end if;
            declare
               Summary_Pages : constant Natural := Pdflib.Pages.Count (Summary);
            begin
               if not With_Pages or else Count = 0 then
                  --  With no comments, the pages and then the page saying so.
                  if With_Pages then
                     for P in 1 .. Last loop
                        Choices.Append (Pdflib.Page_Copies.Page_Choice'(Source => 1, Page => P, others => <>));
                     end loop;
                  end if;
                  for S in 1 .. Summary_Pages loop
                     Choices.Append (Pdflib.Page_Copies.Page_Choice'(Source => 2, Page => S, others => <>));
                  end loop;
               else
                  --  Each page, then the pages its comments start on up to where the next page's start.
                  for P in 1 .. Last loop
                     Choices.Append (Pdflib.Page_Copies.Page_Choice'(Source => 1, Page => P, others => <>));
                     if Heads (P) > 0 then
                        declare
                           Next : Natural := Summary_Pages + 1;
                        begin
                           for Q in P + 1 .. Last loop
                              if Heads (Q) > 0 then
                                 Next := Starts (Heads (Q));
                                 exit;
                              end if;
                           end loop;
                           for S in Starts (Heads (P)) .. Next - 1 loop
                              Choices.Append (Pdflib.Page_Copies.Page_Choice'(Source => 2, Page => S, others => <>));
                           end loop;
                        end;
                     end if;
                  end loop;
               end if;
            end;
         end;
         if Viewer_Files.Write_Parts (Path, Present and then Replace, Fill'Access) then
            return Local.Ready;
         end if;
         return (if Written in Pdflib.Unsupported_Feature | Pdflib.Resource_Limit_Exceeded then Local.Refused
                 else Local.Failed);
      end;
   end Save;

end Viewer_Comment_Summary;
