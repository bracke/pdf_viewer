with Viewer_Limits;
with Viewer_Page_Copies;
with Viewer_Outline_Edits;
with Viewer_Details;
with Pdflib.Page_Copies;
with Viewer_Images;
with Ada.Directories;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with AUnit.Assertions; use AUnit.Assertions;
with Viewer_Files;
with Viewer_Settings;
with Viewer_Chooser;
with Viewer_Sessions; use Viewer_Sessions;
with Viewer_Sources;
with Viewer_Text;
with Pdflib; use Pdflib;
with Pdflib.Documents;
with Pdflib.Limits;
with Pdflib.Cancellation;
with Fixture_PDFs;
procedure Limit_Checks is
   package D renames Ada.Directories;
   package F renames Viewer_Files;
   package Settings renames Viewer_Settings;
   package UTF renames Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
   Root : constant String := (if D.Exists ("share/fonts") then "" else "../");
   Dir : constant String := D.Full_Name (".") & "/limits-" & F.Random_ID;
   App : Controller;
   Id : Session_Id;
   Input : Secret;
   Ok : Boolean;
   Result : Status;
   File : Viewer_Sources.File;
   Doc : Documents.Document;
   Value : Viewer_Text.Reply;
   Token : aliased Cancellation.Token;
   Store : F.Owner;
   Config : Settings.Config;
   Folder : Viewer_Chooser.Listing;
   Data : Unbounded_String;
   function Char (N : Natural) return Wide_Wide_Character is (Wide_Wide_Character'Val (N));
   procedure Drain is
   begin
      while Pending (App) > 0 loop
         Poll (App);
         delay 0.001;
      end loop;
   end Drain;
   procedure Test_Read (Path : String) is
   begin
      Data := F.Read (Path, 1);
      Assert (False, "read unexpectedly succeeded");
   exception
      when F.File_Error => null;
   end Test_Read;
   procedure Check_Preferences is
   begin
      Assert (not F.Acquire (Store, ""), "missing directory");
      Assert (F.Acquire (Store, Dir), "acquire private");
      Assert (Settings.Load (Store, Config) and then Config.Recent.Is_Empty, "default settings");
      for I in 1 .. 22 loop
         Settings.Remember (Config, Dir & I'Image);
      end loop;
      Settings.Remember (Config, Dir & " 5");
      Assert (Config.Recent.Last_Index = 20 and then Settings.Save (Store, Config), "recent limit");
      declare
         Changed : Boolean;
      begin
         Settings.Remember (Config, Dir & " 5", Changed);
         Assert (not Changed and then Config.Recent.Last_Index = 20, "repeat leaves the list unchanged");
         Settings.Remember (Config, Dir & " 6", Changed);
         Assert (Changed, "moved to the top");
      end;
      Config.Bindings (1 .. 2) := [others => Settings.Search];
      Assert (not Settings.Save (Store, Config), "reject duplicate keys");
      Config.Bindings := [others => Settings.Unassigned];
      Assert (Settings.Save (Store, Config), "same configuration");
      Config.Width := 781;
      Config.Auto_Reload := False;
      Config.Dark_Pages := True;
      Config.System_Trust := False;
      Config.Auto_Revocation := True;
      Assert (Settings.Save (Store, Config), "new revision");
      Config.Auto_Reload := True;
      Config.Dark_Pages := False;
      Config.System_Trust := True;
      Config.Auto_Revocation := False;
      Assert (Settings.Load (Store, Config) and then not Config.Auto_Reload and then Config.Dark_Pages
              and then not Config.System_Trust and then Config.Auto_Revocation and then Config.Width = 781,
              "reload, dark page, trust and revocation preferences");
      Assert (not Settings.Config'(others => <>).Auto_Revocation, "revocation is fetched only on request by default");
      Test_Read (Dir & "/settings.toml");
      Test_Read (Dir & "/absent");
      Assert (F.Write (Dir & "/settings.toml", "[", True) and then Settings.Load (Store, Config)
              and then Config.Recovered and then Config.Width = 1024, "TOML fallback");
      Data := F.Read (Dir & "/settings.toml");
      Assert (Length (Data) > 1, "recovered file");
   end Check_Preferences;
   procedure Check_Charges is
   begin
      for Edge in Viewer_Limits.Edge_Size loop
         declare
            Amount : constant Viewer_Limits.Charge := Viewer_Limits.Preview (Edge);
            Used : constant Viewer_Limits.Charge := Viewer_Limits.Capacity - Amount;
         begin
            Assert (Viewer_Limits.Fits (Used, Amount) and then not Viewer_Limits.Fits (Used + 1, Amount)
                    and then Viewer_Limits.Release (Viewer_Limits.Reserve (Used, Amount), Amount) = Used, "bound");
         end;
      end loop;
   end Check_Charges;
   procedure Check_Darken is
      Pixels : Byte_Array := [255, 255, 255, 255, 0, 0, 0, 255, 255, 0, 0, 255, 200, 100, 50, 128, 64, 64, 64, 255];
      Original : constant Byte_Array := Pixels;
   begin
      Viewer_Images.Darken (Pixels);
      Assert (Pixels = [0, 0, 0, 255, 255, 255, 255, 255, 255, 0, 0, 255, 205, 105, 55, 128, 191, 191, 191, 255],
              "inverted lightness keeps hue and alpha");
      Viewer_Images.Darken (Pixels);
      Assert (Pixels = Original, "darkening twice restores the pixels");
   end Check_Darken;
   --  Turns, open ends, the other document of a merge and the list written back from pages.
   --  Entries added after another and at the end, renamed, removed with those below, shown and mapped.
   procedure Check_Outline_Edits is
      package Edits renames Viewer_Outline_Edits;
      List : Edits.Item_Vectors.Vector;
      Rows : Viewer_Details.Rows.Vector;
      Pages : Pdflib.Page_Copies.Choice_Vectors.Vector;
      function Seen return String is
         Result : Unbounded_String;
      begin
         for E of List loop
            Append (Result, " " & To_String (E.Title) & Ada.Strings.Fixed.Trim (E.Level'Image, Ada.Strings.Left)
                    & "p" & Ada.Strings.Fixed.Trim (E.Page'Image, Ada.Strings.Left));
         end loop;
         return To_String (Result);
      end Seen;
   begin
      Assert (Edits.Add (List, 0, "A", 1) = 1 and then Edits.Add (List, 0, "B", 3) = 2
              and then Edits.Add (List, 0, "", 2) = 0, "entries at the end");
      List (2).Level := 2;
      Assert (Edits.Add (List, 1, "C", 2) = 3 and then Seen = " A1p1 B2p3 C1p2", "an entry after another " & Seen);
      Edits.Rename (List, 3, "D");
      Edits.Rename (List, 3, "");
      Assert (Seen = " A1p1 B2p3 D1p2", "renamed " & Seen);
      Rows.Append (Viewer_Details.Row'(Category => Viewer_Details.Information, others => <>));
      Edits.Show (List, Rows);
      Assert (Edits.Count (Rows) = 3 and then Edits.Item_Vectors."=" (Edits.From_Rows (Rows), List),
              "shown in a panel");
      Pages.Append (Pdflib.Page_Copies.Page_Choice'(Source => 1, Page => 2, others => <>));
      Pages.Append (Pdflib.Page_Copies.Page_Choice'(Source => 2, Page => 1, others => <>));
      Pages.Append (Pdflib.Page_Copies.Page_Choice'(Source => 1, Page => 1, others => <>));
      declare
         Copy : constant Pdflib.Page_Copies.Outline_Vectors.Vector := Edits.For_Copy (List, Pages);
      begin
         Assert (Copy (1).Page = 3 and then Copy (2).Page = 0 and then Copy (3).Page = 1
                 and then Copy (2).Level = 2, "the pages of a new PDF");
      end;
      declare
         Left_Out : Viewer_Page_Copies.Page_Sets.Set;
         Order : Pdflib.Page_Copies.Choice_Vectors.Vector;
      begin
         Left_Out.Insert (2);
         Assert (Viewer_Page_Copies.Image (Viewer_Page_Copies.Kept (Order, 4, Left_Out)) = "1, 3-4",
                 "a page left out " & Viewer_Page_Copies.Image (Viewer_Page_Copies.Kept (Order, 4, Left_Out)));
         for P in reverse 1 .. 3 loop
            Order.Append (Pdflib.Page_Copies.Page_Choice'(Source => 1, Page => P, others => <>));
         end loop;
         Assert (Viewer_Page_Copies.Image (Viewer_Page_Copies.Kept (Order, 3, Left_Out)) = "3, 1",
                 "a page left out of a dragged order");
      end;
      Edits.Remove (List, 1);
      Assert (Seen = " D1p2", "removed with the entry below " & Seen);
   end Check_Outline_Edits;

   procedure Check_Turns_And_Merges is
      use type Pdflib.Page_Copies.Source_Number;
      use type Pdflib.Page_Copies.Quarter_Turns;
      Pages : Pdflib.Page_Copies.Choice_Vectors.Vector;
      Entries : Viewer_Page_Copies.Entry_Vectors.Vector;
      function Seen return String is
         Result : Unbounded_String;
      begin
         for C of Pages loop
            Append (Result, " " & (if C.Source = 2 then "b" else "") & Ada.Strings.Fixed.Trim (C.Page'Image,
                    Ada.Strings.Left) & (if C.Turn > 0 then "t" & Ada.Strings.Fixed.Trim (C.Turn'Image,
                    Ada.Strings.Left) else ""));
         end loop;
         return To_String (Result);
      end Seen;
   begin
      Assert (Viewer_Page_Copies.Parse ("2-@90, 1@-90", 3, Pages) and then Seen = " 2t1 3t1 1t3", "turns " & Seen);
      Assert (Viewer_Page_Copies.Parse ("3-1@180", 3, Pages) and then Seen = " 3t2 2t2 1t2", "a turned range " & Seen);
      Assert (Viewer_Page_Copies.Read ("1, 2:2-, 2-3", 3, True, Entries)
              and then Viewer_Page_Copies.Expand (Entries, 3, 4, Pages) and then Seen = " 1 b2 b3 b4 2 3",
              "inserted pages " & Seen);
      Assert (Viewer_Page_Copies.Image (Pages) = "1, 2:2-4, 2-3", "the list of inserted pages");
      Assert (not Viewer_Page_Copies.Expand (Entries, 3, 1, Pages) and then Pages.Is_Empty,
              "pages beyond the other document");
      Assert (Viewer_Page_Copies.Read ("2:1, 2:1", 3, True, Entries)
              and then not Viewer_Page_Copies.Expand (Entries, 3, 2, Pages), "an other page twice");
      Assert (not Viewer_Page_Copies.Read ("2:1", 3, False, Entries), "no other document");
      Assert (Viewer_Page_Copies.Parse ("3, 2, 1@90, 4, 5", 5, Pages)
              and then Viewer_Page_Copies.Image (Pages) = "3-2, 1@90, 4-5", "the list of pages " &
                Viewer_Page_Copies.Image (Pages));
   end Check_Turns_And_Merges;

   procedure Check_Page_Lists is
      type Lists is array (Positive range <>) of Unbounded_String;
      Refused_Lists : constant Lists :=
        [To_Unbounded_String (""), To_Unbounded_String ("1,1"), To_Unbounded_String ("0"), To_Unbounded_String ("4"),
         To_Unbounded_String ("1,"), To_Unbounded_String ("-2"), To_Unbounded_String ("a"),
         To_Unbounded_String ("1-3,2"), To_Unbounded_String ("9999999"), To_Unbounded_String ("1@45"),
         To_Unbounded_String ("2:1"), To_Unbounded_String ("3:1"), To_Unbounded_String ("1@"),
         To_Unbounded_String ("1-,2")];
      Pages : Pdflib.Page_Copies.Choice_Vectors.Vector;
      function Order return String is
         Result : Unbounded_String;
      begin
         for C of Pages loop
            Append (Result, C.Page'Image);
         end loop;
         return To_String (Result);
      end Order;
   begin
      Assert (Viewer_Page_Copies.Parse (" 3, 1-2 ", 3, Pages) and then Order = " 3 1 2", "a page list " & Order);
      Assert (Viewer_Page_Copies.Parse ("9-7;2", 9, Pages) and then Order = " 9 8 7 2", "a falling range " & Order);
      Assert (Viewer_Page_Copies.All_Pages (3) = "1-3" and then Viewer_Page_Copies.All_Pages (1) = "1", "all pages");
      for Bad of Refused_Lists loop
         Assert (not Viewer_Page_Copies.Parse (To_String (Bad), 3, Pages) and then Pages.Is_Empty,
                 "refused page list " & To_String (Bad));
      end loop;
      Check_Turns_And_Merges;
      Check_Outline_Edits;
   end Check_Page_Lists;
   procedure Check_Chooser is
   begin
      Viewer_Chooser.Browse (Folder, Dir & "/absent");
      Assert (Folder.Failed, "bad directory");
      Assert (F.Write (Dir & "/view.PDF", "x"), "case fixture");
      Viewer_Chooser.Browse (Folder, Dir);
      Assert (Folder.Names.Contains ("view.PDF")
              and then Viewer_Chooser.Resolve (Folder, "view.PDF") = D.Compose (D.Full_Name (Dir), "view.PDF")
              and then Viewer_Chooser.Resolve (Folder, "") = ""
              and then Viewer_Chooser.Resolve (Folder, Dir) = Dir, "chooser paths");
      --  A root has no parent: Ada.Directories raises Use_Error for one.
      Assert (Viewer_Chooser.Is_Root ("/") and then Viewer_Chooser.Is_Root ("\\server\share\")
              and then Viewer_Chooser.Is_Root ("\\server\share") and then not Viewer_Chooser.Is_Root (Dir)
              and then not Viewer_Chooser.Is_Root ("\\server\share\dir"), "roots");
      Folder.Folder := To_Unbounded_String ("/");
      Assert (Viewer_Chooser.Resolve (Folder, "../") = "/", "root has no parent");
      Viewer_Chooser.Browse (Folder, "/");
      Assert (not Folder.Names.Contains ("../"), "no parent entry at the root");
   end Check_Chooser;

begin
   Check_Charges;
   Check_Darken;
   Check_Page_Lists;
   Set (Input, UTF.Encode ([Char (255), Char (16#0800#), Char (16#D7FF#), Char (16#10000#), Char (16#10FFFF#)]), Ok);
   Assert (Ok and then Length (Input) = 5, "Unicode password");
   for I in reverse 0 .. 4 loop
      Backspace (Input);
      Assert (Length (Input) = I, "one scalar per erase");
   end loop;
   Type_Character (Input, Char (0));
   Type_Character (Input, Char (16#D800#));
   Set (Input, Character'Val (224) & Character'Val (128), Ok);
   Assert (not Ok and then Length (Input) = 0, "invalid three-byte encoding");
   Poll (App);
   Preview (App, 0, 1, 1, Result);
   Assert (Result = Invalid_State, "no tab");
   Request_Tile (App, 0, (others => <>), Result);
   Assert (Result = Invalid_State, "no viewport");
   Start (App, Root & "share/fonts/urw-base35", Result);
   Open (App, Root & "tests/fixtures/basic.pdf", Id, Result);
   Drain;
   Assert (Allowed (App, Id, Close_Tab), "closable");
   Preview (App, Id, 2, 1, Result);
   Assert (Result = Invalid_Argument, "absent page");
   Preview (App, Id, 1, 2049, Result);
   Assert (Result = Invalid_Argument, "oversize preview");
   Preview (App, Id, 1, 32, Result);
   Preview (App, Id, 1, 32, Result);
   Assert (Pending (App) = 1, "coalesced");
   Request_Tile (App, Id, (Page => 99, others => <>), Result);
   Assert (Result = Invalid_Argument, "bad tile page");
   Request_Text (App, Id, (First => (Page => 2, others => <>), others => <>), Result);
   Assert (Result = Invalid_Argument, "bad text page");
   Drain;
   Request_Tile (App, Id, (Column => 65535, others => <>), Result);
   Drain;
   Assert (Inspect (App, Id).Result = Invalid_Argument, "off-page tile");
   Request_Text (App, Id, (Kind => Viewer_Text.Select_Range, others => <>), Result);
   Drain;
   Shutdown (App);
   Doc.Open_Memory (Fixture_PDFs.Mixed, Limits.Default_Profile, Result);
   Viewer_Text.Run (Doc, (others => <>), True, Token'Unchecked_Access, Value);
   Assert (Value.Code = Invalid_Argument, "empty query");
   Viewer_Text.Run (Doc, (Kind => Viewer_Text.Select_Range, First => (Position => 2, others => <>),
                    others => <>), True, Token'Unchecked_Access, Value);
   Assert (Value.Code = Success and then Value.First.Position = Value.Last.Position
           and then Ada.Strings.Unbounded.Length (Value.Content) = 0, "caret past the end clamps to the end");
   Cancellation.Request (Token);
   Viewer_Text.Run (Doc, (Kind => Viewer_Text.Select_Range, others => <>), True, Token'Unchecked_Access, Value);
   Assert (Value.Code = Cancelled, "cancel extraction");
   Doc.Close;
   Assert (not File.Current, "closed source");
   File.Acquire (Root & "tests/fixtures/absent.pdf", Result);
   Assert (Result /= Success, "absent source");
   Check_Preferences;
   Check_Chooser;
   --  Windows removes no file that is open, the writer lock included.
   F.Release (Store);
   D.Delete_Tree (Dir);
exception
   when others =>  --  AQ: audited exception boundary. Stop workers and remove test data before propagating.
      Shutdown (App);
      F.Release (Store);
      if D.Exists (Dir) then
         D.Delete_Tree (Dir);
      end if;
      raise;
end Limit_Checks;
