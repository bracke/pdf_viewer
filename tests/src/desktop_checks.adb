with Viewer_Window;
with Ada.Strings.Unbounded;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Viewer_State;
with Viewer_Signatures;
with Viewer_Trust;
with Viewer_Files;
with Viewer_Settings;
with Viewer_SyncTeX;
with Guikit.Draw;
with Zlib;
with Ada.Streams.Stream_IO;
with Ada.Directories;
with AUnit.Assertions; use AUnit.Assertions;
with Viewer_Sessions; use Viewer_Sessions;
with Viewer_Chooser;
with Viewer_Desktop;
with Glfw.Input.Keys;
with Guikit.Vulkan;
with Messages.Arguments;
with Messages.Result;
with Messages.Runtime;
with Hostkit.Resources;
with Pdflib;
with Pdflib.Testing.Signing;
with Pdflib.Testing.Writer;

procedure Desktop_Checks is
   package K renames Glfw.Input.Keys;
   package GPU renames Guikit.Vulkan;
   use type GPU.Vulkan_Status, Pdflib.Status;
   Root : constant String := (if Ada.Directories.Exists ("share/fonts") then "" else "../");
   Files : Viewer_Chooser.Paths.Vector;
   Catalog : Messages.Runtime.Instance;
   Baseline : Natural := 0;
   Step : Natural := 0;
   Device : GPU.Vulkan_Renderer;
   Available : Boolean;
   Id : Session_Id;
   --  Look for the command named Name in the open command palette as a person does in Files': type the next
   --  character of its name into the search field, or step up the list when what is typed does not lead to it.
   procedure Seek (Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector; Name : String;
                   Send : in out Viewer_Desktop.Input) is
      package UTF renames Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
      Wanted : constant Wide_Wide_String := UTF.Decode (Name);
   begin
      for N of Tree loop
         if Guikit.Draw."=" (N.Role, Guikit.Draw.Role_Text_Input) then
            declare
               Typed : constant Wide_Wide_String := UTF.Decode (Ada.Strings.Unbounded.To_String (N.Name));
            begin
               if Typed'Length < Wanted'Length
                 and then Wanted (Wanted'First .. Wanted'First + Typed'Length - 1) = Typed
               then
                  Send.Character_Input := Wanted (Wanted'First + Typed'Length);
                  return;
               end if;
            end;
         end if;
      end loop;
      Send.Key := K.Up;
   end Seek;
   function Text (Key : String) return String is
      Args : Messages.Arguments.Arguments;
      Value : constant Messages.Result.Render_Result := Messages.Runtime.Render (Catalog, "en", Key, Args);
   begin
      return Messages.Result.Output_Text (Value.Text);
   end Text;
   procedure Storage is
      use type Ada.Strings.Unbounded.Unbounded_String;
      package F renames Viewer_Files;
      package L renames Viewer_State;
      use type L.Outcome;
      Path : constant String := Ada.Directories.Full_Name (".") & "/storage-" & F.Random_ID;
      Inputs : Viewer_Chooser.Paths.Vector;
      Index : Natural := 0;
      State, First_File : L.Snapshot;
      function Backup return String is (Path & "/" & State.Digest & ".json.bak");
      procedure Break_Write is
      begin
         if Ada.Directories.Exists (Backup) then
            Ada.Directories.Delete_File (Backup);
         end if;
         Ada.Directories.Create_Directory (Backup);
      end Break_Write;
      procedure Inspect_Store
        (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
      is
         pragma Unreferenced (Ink);
         procedure Create_Marks is
         begin
            case Index is
               when 1 =>
                  State := L.Initial (Active);
                  Send.Key := K.Page_Down;
               when 2 =>
                  Assert (Page = 2 and then Quads > 0, "persist page");
                  Send.Key := K.D;
                  Send.Primary := True;
               when 3 =>
                  Send.Key := K.N;
                  Send.Primary := True;
               when 4 => Send.Character_Input := 'A';
               when 5 => Send.Key := K.Enter;
               when 6 =>
                  Send.Key := K.B;
                  Send.Primary := True;
               when 7 => Send.Key := K.Down;
               when 8 => Send.Key := K.E;
               when 9 => Send.Character_Input := 'B';
               when 10 => Send.Key := K.Enter;
               when 11 => Send.Stop := True;
               when others => raise Program_Error;
            end case;
         end Create_Marks;

         procedure Retry_Save is
         begin
            case Index is
               when 12 =>
                  Assert (Page = 2, "restore last page");
                  Break_Write;
                  Send.Key := K.D;
                  Send.Primary := True;
               when 13 =>
                  Assert (Quads = 0, "write error dialog");
                  Send.Key := K.Escape;
               when 14 =>
                  Assert (Quads > 0, "cancel returns to page");
                  Send.Stop := True;
               when 15 =>
                  Assert (Quads = 0, "close cannot lose edits");
                  Ada.Directories.Delete_Directory (Backup);
                  Send.Key := K.R;
               when 16 =>
                  Break_Write;
                  Send.Key := K.D;
                  Send.Primary := True;
               when 17 =>
                  Assert (Quads = 0, "failed new edit");
                  Send.Key := K.D;
               when 18 =>
                  Ada.Directories.Delete_Directory (Backup);
                  Send.Stop := True;
               when others => raise Program_Error;
            end case;
         end Retry_Save;

         procedure Isolate_Errors is
         begin
            case Index is
               when 19 =>
                  First_File := L.Initial (Active);
                  State := First_File;
                  Break_Write;
                  Send.Key := K.D;
                  Send.Primary := True;
               when 20 =>
                  Assert (Quads = 0, "first document save failed");
                  Ada.Directories.Delete_Directory (Backup);
                  Send.Key := K.Escape;
               when 21 =>
                  Send.Key := K.Tab;
                  Send.Primary := True;
               when 22 =>
                  Assert (Active.Digest /= First_File.Digest, "second document active");
                  State := L.Initial (Active);
                  Break_Write;
                  Send.Key := K.D;
                  Send.Primary := True;
               when 23 =>
                  Assert (Quads = 0, "second document save failed");
                  Ada.Directories.Delete_Directory (Backup);
                  Send.Key := K.D;
               when 24 =>
                  Assert (Quads > 0, "discard returned to reader");
                  Send.Stop := True;
               when others => raise Program_Error;
            end case;
         end Isolate_Errors;

      begin
         Index := Index + 1;
         Send := (others => <>);
         case Index is
            when 1 .. 11 => Create_Marks;
            when 12 .. 18 => Retry_Save;
            when 19 .. 24 => Isolate_Errors;
            when others => raise Program_Error;
         end case;
      end Inspect_Store;
      procedure Check_Discard is
      begin
         Inputs.Append (Root & "tests/fixtures/basic.pdf");
         Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Store'Access, Path)
                 and then Index = 24, "isolated discard" & Index'Image);
         declare
            Store : F.Owner;
         begin
            Assert (F.Acquire (Store, Path) and then L.Load (Store, First_File) = L.Ready
                    and then First_File.Entries.Last_Index = 1 and then L.Load (Store, State) = L.Ready
                    and then State.Entries.Last_Index = 3, "discard preserved other tab");
         end;
      end Check_Discard;

   begin
      Inputs.Append (Root & "tests/fixtures/mixed.pdf");
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Store'Access, Path), "state input");
      declare
         Store : F.Owner;
      begin
         Assert (F.Acquire (Store, Path) and then L.Load (Store, State) = L.Ready and then State.Place.Page = 2
                 and then State.Entries.Last_Index = 2 and then State.Entries (2).Body_Text = "AB",
                 "saved marks and edited note");
      end;
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Store'Access, Path)
              and then Index = 15, "retry on close" & Index'Image);
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Store'Access, Path)
              and then Index = 18, "discard" & Index'Image);
      declare
         Store : F.Owner;
      begin
         Assert (F.Acquire (Store, Path) and then L.Load (Store, State) = L.Ready
                 and then State.Entries.Last_Index = 3, "retry persisted and discard did not");
      end;
      Check_Discard;
      Ada.Directories.Delete_Tree (Path);
   exception
      when others =>  --  AQ: audited exception boundary. Remove the temporary desktop profile and propagate.
         if Ada.Directories.Exists (Path) then
            Ada.Directories.Delete_Tree (Path);
         end if;
         raise;
   end Storage;
   procedure Observe
     (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
   is
      Query : constant Wide_Wide_String := "reader";
      Password : constant Wide_Wide_String := "user";
      procedure Press (Key : K.Key; Primary : Boolean := False) is
      begin
         Send.Key := Key;
         Send.Primary := Primary;
      end Press;
      function Frame_Ready return Boolean is (Quads > 0 and then (not Available or else Ink));
      procedure Open_Tabs is
      begin
         case Step is
            when 1 =>
               Assert (Active.Result = Pdflib.IO_Error and then Quads = 0, "missing file failure frame");
               Press (K.W, True);
            when 2 =>
               Assert (Frame_Ready, "content readback");
               Id := Active.Version.Id;
               Press (K.Equal, True);
            when 3 =>
               Assert (Active.Version.Id = Id and then Active.Version.View > 0 and then Quads > 0, "zoom frame");
               Press (K.R, True);
            when 4 =>
               Assert (Quads > 0, "rotated frame");
               Press (K.Tab, True);
            when 5 =>
               Assert (Active.Pages = 4 and then Active.Version.Id /= Id, "select second tab");
               Press (K.Page_Down);
            when 6 =>
               Assert (Page = 2 and then Quads > 0, "page navigation");
               Press (K.Tab, True);
            when others => raise Program_Error;
         end case;
      end Open_Tabs;

      procedure Enter_Password is
      begin
         case Step is
            when 7 .. 10 =>
               Assert (Active.Password = Required and then Quads = 0, "challenge");
               Send.Character_Input := Password (Step - 6);
            when 11 => Press (K.Enter);
            when others => raise Program_Error;
         end case;
      end Enter_Password;

      procedure Check_Password is
      begin
         case Step is
            when 12 =>
               Assert (Active.Security.Encrypted and then Active.Pages > 0 and then Quads > 0, "authenticated reader");
               Press (K.O, True);
            when 13 =>
               Assert (Quads > 0, "the chooser dialog over the document");
               Press (K.Escape);
            when 14 =>
               Assert (Quads > 0, "reader restored");
               Press (K.F1);
            when 15 =>
               Assert (Quads > 0, "palette over the document, as in Files");
               Press (K.Escape);
            when others => raise Program_Error;
         end case;
      end Check_Password;

      procedure Check_Spread is
      begin
         case Step is
            when 16 => Press (K.Tab, True);
            when 17 => Press (K.Tab, True);
            when 18 =>
               Assert (Active.Pages = 4 and then Page = 2, "independent tab position");
               Press (K.M);
            when 19 =>
               Assert (Page = 2 and then Quads >= 2, "paired pages");
               Press (K.Page_Down);
            when 20 =>
               Assert (Page = 4 and then Quads > 0, "odd final spread");
               Press (K.Home);
            when others => raise Program_Error;
         end case;
      end Check_Spread;

      procedure Check_History is
      begin
         case Step is
            when 21 =>
               Assert (Page = 1 and then Quads > 0, "cover");
               Press (K.M);
            when 22 =>
               Assert (Quads > 0, "continuous frame");
               Press (K.B);
            when 23 =>
               --  Shift+F6 is focus mode; F6 alone moves between the panes of a split view, as in Files.
               Press (K.F6);
               Send.Shift := True;
            when 24 =>
               Assert (Quads > 0, "focus frame");
               Press (K.Escape);
            when 25 =>
               Assert (Quads > 0, "exit focus");
               Press (K.G, True);
            when 26 => Send.Character_Input := '3';
            when 27 => Press (K.Enter);
            when 28 =>
               Assert (Page = 3, "page entry");
               Press (K.R, True);
            when 29 =>
               Press (K.Left);
               Send.Alt := True;
            when 30 =>
               Assert (Page = 1, "back");
               Press (K.Right);
               Send.Alt := True;
            when others => raise Program_Error;
         end case;
      end Check_History;

      procedure Find_Text is
      begin
         case Step is
            when 31 =>
               Assert (Page = 3, "forward");
               Press (K.F4);
            when 32 => Press (K.I, True);
            when 33 => Press (K.Escape);
            when 34 =>
               Assert (Page = 3 and then Quads > 0, "return from properties");
               Press (K.Tab, True);
            when 35 => Press (K.Tab, True);
            when 36 =>
               Assert (Active.Version.Id = Id, "text tab");
               Press (K.B);
            when 37 =>
               Press (K.F, True);
            when 38 .. 43 => Send.Character_Input := Query (Step - 37);
            when 44 => Press (K.Enter);
            when 45 =>
               Assert (Quads > 0, "search");
               Press (K.F3);
            when 46 => Press (K.Escape);
            when others => raise Program_Error;
         end case;
      end Find_Text;

      procedure Select_And_Drop is
      begin
         case Step is
            when 47 => Press (K.Key_0, True);
            when 48 =>
               Baseline := Quads;
               Press (K.A, True);
            when 49 =>
               Assert (Quads > Baseline, "selection overlay");
               Press (K.C, True);
            when 50 => Press (K.Escape);
            when 51 =>
               Assert (Quads = Baseline, "selection cleared");
               Press (K.G, True);
            when 52 => Send.Character_Input := '1';
            when 53 => Send.Drop_Path := Ada.Strings.Unbounded.To_Unbounded_String (Root & "tests/fixtures/mixed.pdf");
            when 54 =>
               Assert (Active.Version.Id = Id and then Quads = 0, "drop preserves page entry");
               Press (K.Enter);
            when 55 =>
               Assert (Active.Version.Id /= Id and then Active.Pages > 1, "deferred drop delivered");
               Send.Stop := True;
            when others => raise Program_Error;
         end case;
      end Select_And_Drop;

   begin
      Step := Step + 1;
      Send := (others => <>);
      case Step is
         when 1 .. 6 => Open_Tabs;
         when 7 .. 11 => Enter_Password;
         when 12 .. 15 => Check_Password;
         when 16 .. 20 => Check_Spread;
         when 21 .. 30 => Check_History;
         when 31 .. 46 => Find_Text;
         when 47 .. 55 => Select_And_Drop;
         when others => raise Program_Error;
      end case;
   end Observe;
   --  Continuous facing pages show spreads as rows that scroll into each other.
   procedure Facing_Check is
      Inputs : Viewer_Chooser.Paths.Vector;
      Index : Natural := 0;
      Scrolled : Boolean := False;
      procedure Inspect_Facing
        (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
      is
         pragma Unreferenced (Active, Ink);
      begin
         Index := Index + 1;
         case Index is
            when 1 .. 3 => Send.Key := K.M;
            when 4 =>
               Assert (Page = 1 and then Quads > 0, "cover row");
               Send.Key := K.Page_Down;
            when 5 =>
               Assert (Page = 2 and then Quads >= 2, "facing row");
               Send.Key := K.G;
               Send.Primary := True;
            when 6 => Send.Character_Input := '3';
            when 7 => Send.Key := K.Enter;
            when 8 =>
               Assert (Page = 2, "a jump lands on the row start" & Page'Image);
               Send.Key := K.Down;
            when 9 .. 400 =>
               if Page = 4 then
                  Scrolled := True;
                  Send.Stop := True;
               else
                  Send.Key := K.Down;
               end if;
            when others => raise Program_Error;
         end case;
      end Inspect_Facing;
   begin
      Inputs.Append (Root & "tests/fixtures/mixed.pdf");
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Facing'Access) and then Scrolled,
              "continuous facing pages" & Index'Image);
   end Facing_Check;

   --  SyncTeX records of a copy of mixed.pdf: a plain parse, a gzip load,
   --  both directions of search, then a forward search and a primary click
   --  in the desktop.
   procedure SyncTeX_Check is
      package F renames Viewer_Files;
      package S renames Viewer_SyncTeX;
      use Ada.Strings.Unbounded;
      LF : constant Character := ASCII.LF;
      Dir : constant String := Ada.Directories.Full_Name (".") & "/synctex-" & F.Random_ID;
      Records : constant String :=
        "SyncTeX Version:1" & LF & "Input:1:/work/./main.tex" & LF & "Input:2:/work/chapter.tex" & LF
        & "Input:3:/work/appendix/chapter.tex" & LF
        & "Output:pdf" & LF & "Magnification:1000" & LF & "Unit:1" & LF & "X Offset:0" & LF & "Y Offset:0" & LF
        & "Content:" & LF & "!100" & LF & "{1" & LF & "[1,5:4736286,4736286:30000000,2000000,0" & LF
        & "h1,6:4736286,6000000:20000000,655360,0" & LF & "]" & LF & "}1" & LF & "{3" & LF
        & "h2,30:4736286,20000000:20000000,655360,0" & LF & "x2,31,4:5000000,30000000" & LF & "}3" & LF
        & "{4" & LF & "h3,29:4736286,5000000:20000000,655360,0" & LF
        & "h3,30:4736286,10000000:20000000,655360,0" & LF & "}4" & LF
        & "Postamble:" & LF;
      Item : S.Index;
      Valid : Boolean;
      Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
      Index : Natural := 0;
      Found : Boolean := False;
      procedure Write (Path : String; Data : Zlib.Byte_Array) is
         use Ada.Streams.Stream_IO;
         Output : File_Type;
      begin
         Create (Output, Out_File, Path);
         Zlib.Byte_Array'Write (Stream (Output), Data);
         Close (Output);
      end Write;
      function Bytes (Value : String) return Zlib.Byte_Array is
         Result : Zlib.Byte_Array (0 .. Value'Length - 1);
      begin
         for I in Value'Range loop
            Result (I - Value'First) := Character'Pos (Value (I));
         end loop;
         return Result;
      end Bytes;
      procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
      begin
         Tree := Nodes;
      end Capture;
      procedure Inspect_Source
        (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
      is
         pragma Unreferenced (Active, Quads, Ink);
      begin
         Index := Index + 1;
         Assert (Index < 2_000, "bounded SyncTeX run");
         if Page = 3 and then not Found then
            for N of Tree loop
               Found := Found or else Ada.Strings.Unbounded.Index (N.Name, "/work/chapter.tex:30") > 0;
            end loop;
            Send := (Pointer => (if Index mod 2 = 0 then Viewer_Desktop.Down else Viewer_Desktop.Up),
                     X => 500, Y => 400, Primary => True, others => <>);
         elsif Found then
            Send.Stop := True;
         end if;
      end Inspect_Source;
      Packing : Zlib.Status_Code;
      Line : S.Source;
      Place : S.Location;
      Target : Unbounded_String;
      Number : Natural;
   begin
      S.Parse ("not SyncTeX" & LF, Item, Valid);
      Assert (not Valid, "text without a SyncTeX header");
      S.Parse (Records, Item, Valid);
      Assert (Valid, "plain SyncTeX");
      Line := S.Inverse (Item, (1, 100.0, 85.0));
      Assert (Line.File = "/work/./main.tex" and then Line.Line = 6, "innermost box" & Line.Line'Image);
      Assert (S.Inverse (Item, (1, 100.0, 60.0)).Line = 5, "enclosing box");
      Assert (S.Inverse (Item, (3, 500.0, 500.0)).Line = 31, "nearest record");
      Assert (S.Inverse (Item, (2, 100.0, 100.0)).Line = 0, "page without records");
      Place := S.Forward (Item, "chapter.tex", 30);
      Assert (Place.Page = 3 and then abs (Place.Y - 304.03) < 0.1, "forward to a line" & Place.Y'Image);
      Assert (S.Forward (Item, "/work/main.tex", 6).Page = 1, "recorded ./ components");
      Assert (S.Forward (Item, "chapter.tex", 29).Page = 3, "nearest later line, in the input read first");
      Assert (S.Forward (Item, "appendix/chapter.tex", 30).Page = 4
              and then S.Forward (Item, "/work/appendix/chapter.tex", 30).Page = 4,
              "the input that names the file most closely");
      Assert (S.Forward (Item, "other.tex", 1).Page = 0 and then S.Forward (Item, "chapter.tex", 32).Page = 0,
              "no records");
      S.Split_Target ("30:chapter.tex", Target, Number);
      Assert (Target = "chapter.tex" and then Number = 30, "target");
      S.Split_Target ("x:chapter.tex", Target, Number);
      Assert (Number = 0, "malformed target");
      Ada.Directories.Create_Directory (Dir);
      Ada.Directories.Copy_File (Root & "tests/fixtures/mixed.pdf", Dir & "/doc.pdf");
      Assert (S.Sidecar (Dir & "/doc.pdf") = "", "no SyncTeX file yet");
      Write (Dir & "/doc.synctex.gz", Zlib.GZip (Bytes (Records), Status => Packing));
      Assert (S.Sidecar (Dir & "/doc.pdf") = Dir & "/doc.synctex.gz", "gzip SyncTeX file");
      S.Load (Dir & "/doc.synctex.gz", Item, Valid);
      Assert (Valid and then S.Forward (Item, "chapter.tex", 30).Page = 3, "gzip load");
      declare
         Inputs : Viewer_Chooser.Paths.Vector;
      begin
         Inputs.Append (Dir & "/doc.pdf");
         Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Source'Access,
                                      Observe_Tree => Capture'Access, Source_Target => "30:chapter.tex")
                 and then Found, "forward and inverse search" & Index'Image);
      end;
      Ada.Directories.Delete_Tree (Dir);
   exception
      when others =>  --  AQ: audited exception boundary. Remove the copied document and propagate.
         if Ada.Directories.Exists (Dir) then
            Ada.Directories.Delete_Tree (Dir);
         end if;
         raise;
   end SyncTeX_Check;

   --  F10 splits one document into two panes that turn pages on their own;
   --  a click in a pane makes it the one keys act on.
   procedure Split_Check is separate;

   --  The bottom bar shows the page, the document's size in kilobytes and pages, and the zoom, which its slider
   --  sets by a press and a drag.
   procedure Bottom_Bar_Check is separate;
   type Key_Name is access constant String;
   Option_Keys : constant array (1 .. 3) of Key_Name :=
     [new String'("literal"), new String'("words"), new String'("invisible")];
   procedure Search_Form_Check is separate;
   --  The sidebar's thumbnails scroll with the wheel and take the arrows after a click; Ctrl+E opens a grid of every
   --  page, where arrows choose and Enter or a click shows one.
   procedure Overview_Check is separate;
   --  Ctrl+Alt+R shows a page's text wrapped to the window, its heading and its table rows, follows the reader to the
   --  next page, scrolls, and Esc shows the page again.
   procedure Reflow_Check is separate;
   --  A document's layers listed in Details, switched with the sidebar rows, the reflowed text following them;
   --  a locked layer kept, and a radio group keeping one layer on.
   procedure Layers_Check is separate;
   procedure Chooser_Check is separate;
   procedure Tab_Bar_Check is separate;
   --  Ctrl+K and two clicks copy a region; headless, the image is only encoded.
   procedure Snapshot_Check is
      Inputs : Viewer_Chooser.Paths.Vector;
      Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
      Index, Stage : Natural := 0;
      procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
      begin
         Tree := Nodes;
      end Capture;
      function Shows (Value : String) return Boolean is
        (for some N of Tree => Ada.Strings.Unbounded.Index (N.Name, Value) > 0);
      procedure Inspect_Copy
        (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
      is
         pragma Unreferenced (Active, Page, Quads, Ink);
      begin
         Index := Index + 1;
         Assert (Index < 2_000, "bounded copy" & Stage'Image);
         Stage := Stage + (if Stage in 0 .. 4 then 1 else 0);
         case Stage is
            when 1 =>
               Send.Key := K.K;
               Send.Primary := True;
            when 2 => Send := (Pointer => Viewer_Desktop.Down, X => 500, Y => 300, others => <>);
            when 3 => Send := (Pointer => Viewer_Desktop.Up, X => 500, Y => 300, others => <>);
            when 4 => Send := (Pointer => Viewer_Desktop.Down, X => 640, Y => 420, others => <>);
            when 5 =>
               if Shows (Text ("copy_region_done")) then
                  Stage := 6;
                  Send.Stop := True;
               end if;
            when others => null;
         end case;
      end Inspect_Copy;
   begin
      Inputs.Append (Root & "tests/fixtures/mixed.pdf");
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Copy'Access,
                                   Observe_Tree => Capture'Access) and then Stage = 6, "copied region" & Stage'Image);
   end Snapshot_Check;

   --  A signed document announces its signature, and Details lists it with the signer.
   procedure Signature_Check is separate;

   --  A click on a text field opens its dialog; the typed value is kept for a saved copy and shown
   --  in the accessibility tree.
   procedure Fill_Check is
      use type Guikit.Draw.Accessibility_Role;
      use type Ada.Strings.Unbounded.Unbounded_String;
      Path : constant String := Ada.Directories.Full_Name (".") & "/fill-state-" & Viewer_Files.Random_ID;
      Inputs : Viewer_Chooser.Paths.Vector;
      Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
      Index, Stage : Natural := 0;
      procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
      begin
         Tree := Nodes;
      end Capture;
      function Field return Natural is
      begin
         for I in 1 .. Tree.Last_Index loop
            if Tree (I).Role = Guikit.Draw.Role_Text_Input and then Tree (I).Name = "Name" then
               return I;
            end if;
         end loop;
         return 0;
      end Field;
      function Shows (Value : String) return Boolean is
        (for some N of Tree => Ada.Strings.Unbounded.Index (N.Name, Value) > 0);
      procedure Inspect_Fill
        (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
      is
         pragma Unreferenced (Active, Page, Quads, Ink);
      begin
         Index := Index + 1;
         Assert (Index < 2_000, "bounded fill" & Stage'Image);
         case Stage is
            when 0 =>
               --  Give the saved state time to load, so the value is kept with it.
               if Field > 0 and then Index > 30 then
                  Send := (Pointer => Viewer_Desktop.Down, X => Tree (Field).X + Tree (Field).Width / 2,
                           Y => Tree (Field).Y + Tree (Field).Height / 2, others => <>);
                  Stage := 1;
               end if;
            when 1 =>
               Send := (Pointer => Viewer_Desktop.Up, others => <>);
               Stage := 2;
            when 2 =>
               Assert (Shows (Text ("fill_text")), "fill dialog");
               Send.Character_Input := '!';
               Stage := 3;
            when 3 =>
               Send.Key := K.Enter;
               Stage := 4;
            when 4 =>
               if Shows (Text ("field_kept")) and then Field > 0 then
                  Assert (Tree (Field).Description = "Ada!",
                          "value " & Ada.Strings.Unbounded.To_String (Tree (Field).Description));
                  Stage := 5;
                  Send.Stop := True;
               end if;
            when 10 =>
               --  Reopened: the value comes back from the saved state without any input.
               if Field > 0 and then Tree (Field).Description = "Ada!" then
                  Stage := 11;
                  Send.Stop := True;
               end if;
            when others => null;
         end case;
      end Inspect_Fill;
   begin
      Inputs.Append (Root & "tests/fixtures/basic.pdf");
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Fill'Access, Path,
                                   Observe_Tree => Capture'Access) and then Stage = 5, "filled a field" & Stage'Image);
      Stage := 10;
      Index := 0;
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Fill'Access, Path,
                                   Observe_Tree => Capture'Access) and then Stage = 11, "kept a field" & Stage'Image);
      Ada.Directories.Delete_Tree (Path);
   exception
      when others =>  --  AQ: audited exception boundary. Remove the temporary desktop profile and propagate.
         if Ada.Directories.Exists (Path) then
            Ada.Directories.Delete_Tree (Path);
         end if;
         raise;
   end Fill_Check;

   --  An attachment is listed in Details; Enter on it opens the save dialog with a safe name, and the
   --  saved file holds its decoded bytes.
   procedure Attachment_Check is separate;
   procedure Drawing_Check is separate;
   --  A rectangle drawn on the second page of a continuous layout lands on that page.
   procedure Continuous_Drawing_Check is separate;
   --  A triangle clicked corner by corner and a stamp with its proposed text land in the annotated copy.
   procedure Shapes_Check is separate;
   procedure Annotation_Edit_Check is separate;
   procedure Link_Edit_Check is separate;
   procedure Signature_Picture_Check is separate;
   procedure Reply_Signature_Check is separate;
   --  Windows open, take a dragged tab, show an open file and close.
   procedure Window_Check is separate;
   procedure Session_Check is separate;
   procedure Annotation_Frame_Check is separate;
   procedure Page_Copy_Check is separate;
   procedure Compare_Check is separate;
   procedure Crop_Outline_Check is separate;
   procedure In_Place_Check is separate;
   procedure Print_Check is separate;
   procedure Media_Check is separate;
   --  An area marked on the page and a redacted copy saved: the letters under it are gone from the copy.
   procedure Redact_Check is separate;
   --  Saves a smaller copy and checks its picture was scaled down and its text kept.
   procedure Smaller_Check is separate;
   --  A box drawn on the page and a copy saved with a picture in it (pdflib D73).
   procedure Picture_Check is separate;
   --  The flattened copy saved through the window (pdflib D70): its annotations and form fields drawn into the page.
   procedure Flatten_Check is separate;
   --  The copy for fast web view saved through the window (pdflib D74): its linearization dictionary first.
   procedure Linearize_Check is separate;
   --  A PDF/A check through the window names what keeps a document from PDF/A-2b, a copy fixes it and checks clean,
   --  and a copy of device CMYK is refused (pdflib D76).
   procedure Archive_Check is separate;
   --  A folder searched through the window, its places listed, and the file of one opened at its page.
   procedure Folder_Search_Check is separate;
   procedure Batch_Check is separate;
   procedure Stamp_Comment_Check is separate;
   --  Sign a copy with a key file and its password, which no kept file holds.
   procedure Sign_Check is separate;
   --  Ctrl+Comma opens the settings panel; its changes are saved at once, and Reset settings puts them back.
   procedure Settings_Check is separate;

   --  F12 reads the shown page aloud and follows the reader to the next one.
   procedure Speech_Check is
      Inputs : Viewer_Chooser.Paths.Vector;
      Tree : Guikit.Draw.Accessibility_Node_Vectors.Vector;
      Index : Natural := 0;
      Stage : Natural := 0;
      procedure Capture (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector) is
      begin
         Tree := Nodes;
      end Capture;
      function Shows (Value : String) return Boolean is
        (for some N of Tree => Ada.Strings.Unbounded.Index (N.Name, Value) > 0);
      procedure Inspect_Speech
        (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
      is
         pragma Unreferenced (Active, Quads, Ink);
      begin
         Index := Index + 1;
         Assert (Index < 2_000, "bounded reading aloud" & Stage'Image);
         if Stage = 0 then
            Stage := 1;
            Send.Key := K.F12;
         elsif Stage = 1 and then Shows (Text ("read_aloud_page") & " 1") then
            Stage := 2;
            Send.Key := K.Page_Down;
         elsif Stage = 2 and then Page = 2 and then Shows (Text ("read_aloud_page") & " 2") then
            Stage := 3;
            Send.Key := K.F12;
         elsif Stage = 3 and then Shows (Text ("read_aloud_off")) then
            Stage := 4;
            Send.Stop := True;
         end if;
      end Inspect_Speech;
   begin
      Inputs.Append (Root & "tests/fixtures/mixed.pdf");
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Speech'Access,
                                   Observe_Tree => Capture'Access) and then Stage = 4,
              "reading aloud" & Stage'Image);
   end Speech_Check;

   --  F2 adds a framed lens over the page at the pointer, which sharpens as tiles at twice the zoom
   --  arrive, and removes it again.
   procedure Magnifier_Check (Zoomed : Boolean := False) is
      Inputs : Viewer_Chooser.Paths.Vector;
      Index, Plain, Waited, Steps : Natural := 0;
      Done : Boolean := False;
      procedure Inspect_Lens
        (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
      is
         pragma Unreferenced (Active, Page, Ink);
      begin
         --  Past 400%, where the zoom cannot double: twenty steps in reach the 800% limit.
         if Zoomed and then Steps < 20 then
            Steps := Steps + 1;
            Send.Key := K.Equal;
            return;
         end if;
         Index := Index + 1;
         case Index is
            when 1 => Send := (Pointer => Viewer_Desktop.Move, X => 600, Y => 300, others => <>);
            when 2 =>
               Plain := Quads;
               Send.Key := K.F2;
            when 3 =>
               Assert (Quads >= Plain + 2, "lens frame and page images" & Plain'Image & Quads'Image);
            when 4 =>
               --  Stretching adds the frame and at most one copy of each page image, so only tiles
               --  rendered at twice the zoom take the count further. They come from the workers.
               Waited := Waited + 1;
               Assert (Waited < 500, "sharp lens tiles" & Plain'Image & Quads'Image);
               if Quads > 2 * Plain + 1 then
                  Send := (Pointer => Viewer_Desktop.Move, X => 620, Y => 320, others => <>);
               else
                  Index := 3;
               end if;
            when 5 =>
               Assert (Quads >= Plain + 2, "lens follows the pointer");
               Send.Key := K.F2;
            when 6 =>
               Assert (Quads = Plain, "lens removed" & Quads'Image);
               Done := True;
               Send.Stop := True;
            when others => raise Program_Error;
         end case;
      end Inspect_Lens;
   begin
      Inputs.Append (Root & "tests/fixtures/mixed.pdf");
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Lens'Access) and then Done,
              "magnifier" & Zoomed'Image & Index'Image & Waited'Image);
   end Magnifier_Check;

   --  A presentation steps single fitted pages, turns them by itself and
   --  returns to the facing layout it started from.
   procedure Presentation_Check is
      package F renames Viewer_Files;
      Path : constant String := Ada.Directories.Full_Name (".") & "/present-" & F.Random_ID;
      Inputs : Viewer_Chooser.Paths.Vector;
      Index : Natural := 0;
      Finished, Restored : Boolean := False;
      procedure Inspect_Presentation
        (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
      is
         pragma Unreferenced (Active, Quads, Ink);
      begin
         Index := Index + 1;
         Assert (Index < 20_000, "bounded presentation");
         case Index is
            when 1 => Send.Key := K.M;
            when 2 => Send.Key := K.Page_Down;
            when 3 =>
               Assert (Page = 2, "facing pages before presenting");
               Send.Key := K.F5;
            when 4 => Send.Key := K.Space;
            when 5 =>
               Assert (Page = 3, "space turns one page at a time" & Page'Image);
               Send.Key := K.Left;
            when 6 =>
               Assert (Page = 2, "left turns back");
               Send.Key := K.A;
            when others =>
               if Page = 3 and then not Finished then
                  Finished := True;
                  Send.Key := K.Escape;
               elsif Finished and then not Restored then
                  Assert (Page = 2, "back on the spread start" & Page'Image);
                  Restored := True;
                  Send.Key := K.Page_Down;
               elsif Restored then
                  Assert (Page = 4, "facing layout restored" & Page'Image);
                  Send.Stop := True;
               end if;
         end case;
      end Inspect_Presentation;
   begin
      Ada.Directories.Create_Directory (Path);
      declare
         Store : F.Owner;
         Config : Viewer_Settings.Config;
      begin
         Config.Advance_Seconds := 1;
         Assert (F.Acquire (Store, Path) and then Viewer_Settings.Save (Store, Config), "presentation settings");
      end;
      Inputs.Append (Root & "tests/fixtures/mixed.pdf");
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Presentation'Access, Path)
              and then Finished, "presentation" & Index'Image);
      Ada.Directories.Delete_Tree (Path);
   exception
      when others =>  --  AQ: audited exception boundary. Remove the private settings and propagate.
         if Ada.Directories.Exists (Path) then
            Ada.Directories.Delete_Tree (Path);
         end if;
         raise;
   end Presentation_Check;

   --  A document rewritten on disk reopens by itself at the same page.
   procedure Reload_Check is
      package F renames Viewer_Files;
      Path : constant String := Ada.Directories.Full_Name (".") & "/reload-" & F.Random_ID & ".pdf";
      Data : constant String := Ada.Strings.Unbounded.To_String (F.Read (Root & "tests/fixtures/mixed.pdf"));
      Inputs : Viewer_Chooser.Paths.Vector;
      Index : Natural := 0;
      Before : Viewer_Sessions.Generation := 0;
      Rewritten, Reopened : Boolean := False;
      procedure Inspect_Reload
        (Active : Snapshot; Page, Quads : Natural; Ink : Boolean; Send : out Viewer_Desktop.Input)
      is
         pragma Unreferenced (Quads, Ink);
      begin
         Index := Index + 1;
         Assert (Index < 20_000, "bounded reload");
         if not Rewritten then
            if Page < 3 then
               Send.Key := K.Page_Down;
            else
               Before := Active.Version.Document;
               Assert (F.Write (Path, Data & "%changed" & ASCII.LF, True), "rewrite source");
               Rewritten := True;
            end if;
         elsif Active.Version.Document > Before + 1 and then not Active.Changed and then Active.Pages = 4 then
            Assert (Page = 3, "reopened at the same page" & Page'Image);
            Reopened := True;
            Send.Stop := True;
         end if;
      end Inspect_Reload;
   begin
      Assert (F.Write (Path, Data), "reload sample");
      Inputs.Append (Path);
      Assert (Viewer_Desktop.Show (Inputs, Text'Access, True, False, Inspect_Reload'Access) and then Reopened,
              "automatic reload");
      Ada.Directories.Delete_File (Path);
   exception
      when others =>  --  AQ: audited exception boundary. Remove the scratch document and propagate.
         if Ada.Directories.Exists (Path) then
            Ada.Directories.Delete_File (Path);
         end if;
         raise;
   end Reload_Check;

begin
   Messages.Runtime.Initialize (Catalog, Hostkit.Resources.Beside_Executable ("share/catalogs/pdf_viewer.catalog"));
   Files.Append (Root & "tests/fixtures/basic.pdf");
   Files.Append (Root & "tests/fixtures/mixed.pdf");
   Files.Append (Root & "../pdflib/tests/fixtures/encryption/office-calc-aes-256.pdf");
   Files.Append (Root & "tests/fixtures/missing.pdf");
   Available := GPU.Initialize_Headless (Device, 128, 128) = GPU.Vulkan_Swapchain_Ready;
   GPU.Shutdown (Device);
   Assert (Viewer_Window.Show ("Test", "Welcome", "Quit", True, Available), "presentation readback");
   Assert (Viewer_Desktop.Show (Files, Text'Access, True, Available, Observe'Access) and then Step = 55,
           "reader inspection" & Step'Image);
   Storage;
   Reload_Check;
   Facing_Check;
   Presentation_Check;
   Magnifier_Check;
   Magnifier_Check (Zoomed => True);
   SyncTeX_Check;
   Speech_Check;
   Reflow_Check;
   Layers_Check;
   Snapshot_Check;
   Split_Check;
   Fill_Check;
   Signature_Check;
   Attachment_Check;
   Drawing_Check;
   Continuous_Drawing_Check;
   Shapes_Check;
   Annotation_Edit_Check;
   Link_Edit_Check;
   Signature_Picture_Check;
   Reply_Signature_Check;
   Window_Check;
   Session_Check;
   Annotation_Frame_Check;
   Page_Copy_Check;
   Compare_Check;
   Crop_Outline_Check;
   In_Place_Check;
   Print_Check;
   Media_Check;
   Redact_Check;
   Picture_Check;
   Smaller_Check;
   Flatten_Check;
   Linearize_Check;
   Archive_Check;
   Folder_Search_Check;
   Batch_Check;
   Stamp_Comment_Check;
   Sign_Check;
   Settings_Check;
   Bottom_Bar_Check;
   Search_Form_Check;
   Overview_Check;
   Tab_Bar_Check;
   Chooser_Check;
end Desktop_Checks;
