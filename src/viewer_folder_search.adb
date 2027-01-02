with Ada.Characters.Handling;
with Ada.Directories;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Hostkit.Fs;
with Pdflib.Contexts;
with Pdflib.Diagnostics;
with Pdflib.Documents;
with Pdflib.Pages;
with Pdflib.Search;
with Pdflib.Security;
with Viewer_Copies;
with Viewer_Sources;

package body Viewer_Folder_Search is
   package D renames Ada.Directories;
   package UTF renames Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
   package Sorting is new Path_Vectors.Generic_Sorting;
   use Ada.Strings.Unbounded;
   use type Pdflib.Status, Pdflib.Cancellation.Token_Access, Ada.Directories.File_Size;

   --  The PDFs of Folder and the folders inside it, at most Most_Files of them and Deepest levels down; links and
   --  hidden names are passed over. More is set when there were more.
   procedure Gather (Folder : String; Depth : Natural; Found : in out Path_Vectors.Vector; More : in out Boolean) is
      Search : D.Search_Type;
      Item : D.Directory_Entry_Type;
      Folders, Files : Path_Vectors.Vector;
      use type D.File_Kind;
   begin
      D.Start_Search (Search, Folder, "", [D.Directory | D.Ordinary_File => True, others => False]);
      while D.More_Entries (Search) loop
         D.Get_Next_Entry (Search, Item);
         declare
            Name : constant String := D.Simple_Name (Item);
            Full : constant String := D.Full_Name (Item);
         begin
            if Name /= "" and then Name (Name'First) /= '.' and then not Hostkit.Fs.Is_Link (Full) then
               if D.Kind (Item) = D.Directory then
                  Folders.Append (Full);
               elsif Ada.Characters.Handling.To_Lower (D.Extension (Name)) = "pdf" then
                  Files.Append (Full);
               end if;
            end if;
         end;
      end loop;
      D.End_Search (Search);
      Sorting.Sort (Files);
      Sorting.Sort (Folders);
      for F of Files loop
         if Natural (Found.Length) = Most_Files then
            More := True;
            return;
         end if;
         Found.Append (F);
      end loop;
      for F of Folders loop
         if Depth = Deepest then
            More := True;
         else
            Gather (F, Depth + 1, Found, More);
         end if;
      end loop;
   exception
      --  AQ: a folder that cannot be read, or that changes while it is read, is passed over.
      when D.Name_Error | D.Use_Error =>
         More := True;
   end Gather;

   procedure Collect (Folder : String; Files : out Path_Vectors.Vector; Complete : out Boolean) is
      More : Boolean := False;
   begin
      Files.Clear;
      Gather (D.Full_Name (Folder), 0, Files, More);
      Complete := not More;
   end Collect;

   --  Searches one PDF, adding at most Room hits; False when it could not be searched.
   function Search_File
     (Path : String; Query : Wide_Wide_String; Room : Natural; Hits : in out Hit_Vectors.Vector;
      More : in out Boolean; Cancel : Pdflib.Cancellation.Token_Access) return Boolean
   is
      Input : aliased Viewer_Sources.File;
      Library : Pdflib.Contexts.Context;
      Doc : Pdflib.Documents.Document;
      Result : Pdflib.Status;
      Found : Pdflib.Search.Search_Result;
      Messages : Pdflib.Diagnostics.Diagnostic_List;
      Options : constant Pdflib.Search.Search_Options :=
        (Case_Fold => True, Normalize_NFC => True, Normalize_Whitespace => True,
         Max_Matches => Integer'Min (Room, Most_Per_File), others => <>);
   begin
      if D.Size (Path) > Largest_File then
         return False;
      end if;
      Input.Acquire (Path, Result);
      if Result = Pdflib.Success then
         Library.Create (Result => Result);
      end if;
      if Result = Pdflib.Success then
         Doc.Open_Source (Input'Unchecked_Access, Library, Result, Cancel => Cancel, Repair => True);
      end if;
      --  Protected documents are not opened with a password, and their rights are not guessed.
      if Result /= Pdflib.Success or else Pdflib.Security.Info (Doc).Encrypted or else Pdflib.Pages.Count (Doc) = 0
      then
         return False;
      end if;
      if Viewer_Copies.Standard_Fonts /= "" then
         declare
            Fonts : Pdflib.Status;
         begin
            Doc.Set_Standard_Font_Directory (Viewer_Copies.Standard_Fonts, Fonts);
         end;
      end if;
      Pdflib.Search.Find (Doc, Query, 1, Pdflib.Pages.Count (Doc), Found, Messages, Result, Options, Cancel => Cancel);
      if Result /= Pdflib.Success then
         return False;
      end if;
      for I in 1 .. Pdflib.Search.Match_Count (Found) loop
         Hits.Append (Hit'(Path => To_Unbounded_String (Path), Page => Pdflib.Search.Get (Found, I).Page,
                           Found => To_Unbounded_String (UTF.Encode (Pdflib.Search.Matched_Text (Found, I)))));
      end loop;
      if Pdflib.Search.Truncated (Found) then
         More := True;
      end if;
      return True;
   exception
      --  AQ: a file that goes away or cannot be read while it is searched counts as not searched.
      when D.Name_Error | D.Use_Error =>
         return False;
   end Search_File;

   --  The UTF-8 Query as characters, or nothing when it is not UTF-8.
   function Decoded (Query : String) return Wide_Wide_String is
   begin
      return UTF.Decode (Query);
   exception
      --  AQ: a query that is not UTF-8 is no query.
      when Ada.Strings.UTF_Encoding.Encoding_Error => return "";
   end Decoded;

   function Search
     (Folder, Query : String; Hits : out Hit_Vectors.Vector; Covered : out Summary;
      Cancel : Pdflib.Cancellation.Token_Access := null) return Outcome
   is
      Paths : Path_Vectors.Vector;
      More : Boolean := False;
      Text : constant Wide_Wide_String := Decoded (Query);

      use type D.File_Kind;
   begin
      Hits.Clear;
      Covered := (others => <>);
      if Text'Length = 0 or else Text'Length > Pdflib.Search.Max_Query_Length then
         return Bad_Query;
      elsif Folder = "" or else not D.Exists (Folder) or else D.Kind (Folder) /= D.Directory then
         return No_Folder;
      end if;
      Gather (D.Full_Name (Folder), 0, Paths, More);
      for P of Paths loop
         if Cancel /= null and then Pdflib.Cancellation.Is_Requested (Cancel.all) then
            return Stopped;
         elsif Natural (Hits.Length) = Most_Hits then
            More := True;
            exit;
         elsif Search_File (P, Text, Most_Hits - Natural (Hits.Length), Hits, More, Cancel) then
            Covered.Searched := Covered.Searched + 1;
         else
            Covered.Skipped := Covered.Skipped + 1;
         end if;
      end loop;
      Covered.Complete := not More;
      return Done;
   end Search;
end Viewer_Folder_Search;
