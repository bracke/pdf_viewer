with Jsonlib.Documents;
with Jsonlib.Parsers;
with Jsonlib.Errors;
with Viewer_Text;
with Ada.Directories;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with AUnit.Assertions; use AUnit.Assertions;
with Viewer_Files;
with Viewer_Settings;
with Viewer_State; use Viewer_State;
with Viewer_Sessions;
with Pdflib;
procedure State_Checks is
   package D renames Ada.Directories;
   package F renames Viewer_Files;
   package Settings renames Viewer_Settings;
   package S renames Viewer_Sessions;
   use type Pdflib.Status, Settings.Shortcuts;
   Root : constant String := (if D.Exists ("share/fonts") then "" else "../");
   Temp : constant String := D.Full_Name (".") & "/check-" & F.Random_ID;
   Dir : constant String := Temp & "/private";
   Original : constant String := Temp & "/sample.pdf";
   Renamed : constant String := Temp & "/copy.pdf";
   Output : constant String := Temp & "/out.json";
   MD : constant String := Temp & "/out.md";
   Store, Second : F.Owner;
   Config, Loaded : Settings.Config;
   Value, Old, Again : Snapshot;
   App : S.Controller;
   Code : Pdflib.Status;
   function Inspect (Path : String) return Snapshot is
      Id : S.Session_Id;
      Info : S.Snapshot;
   begin
      S.Open (App, Path, Id, Code);
      while S.Pending (App) > 0 loop
         S.Poll (App);
         delay 0.001;
      end loop;
      Info := S.Inspect (App, Id);
      S.Close (App, Id);
      Assert (Info.Result = Pdflib.Success, "state source");
      return Initial (Info);
   end Inspect;
   M : Mark := (Kind => Highlight, Body_Text => To_Unbounded_String ("[link](file) <b>"),
                Quote => To_Unbounded_String ("Reader"), others => <>);
   procedure Check_Round_Trip is
   begin
      D.Create_Directory (Temp);
      Assert (F.Acquire (Store, Dir), "writer");
      Assert (not F.Acquire (Second, Dir) and then not F.Writable (Second), "exclusive writer");
      D.Copy_File (Root & "tests/fixtures/basic.pdf", Original);
      D.Copy_File (Original, Renamed);
      S.Start (App, Root & "share/fonts/urw-base35", Code);
      Settings.Remember (Config, Original);
      Config.Bindings (1) := Settings.Bookmark;
      Config.Bindings (35) := Settings.Show_Outline;
      Config.Separate_Cover := False;
      Assert (Settings.Save (Store, Config) and then Settings.Load (Second, Loaded)
              and then Loaded.Recent.First_Element = Original and then Config.Bindings = Loaded.Bindings
              and then not Loaded.Separate_Cover, "preferences");
      Value := Inspect (Original);
      Assert (Load (Store, Value) = Missing, "initial");
      Value.Place := (1, (15.25, 42.375), 1.875, 270, 2, 1);
      M.Boxes.Append (Viewer_Text.Region'(1, [(1.0, 3.0), (4.0, 4.0), (5.0, 6.0), (2.0, 5.0)]));
      Assert (Put (Value, M) and then Save (Second, Value) = Read_Only, "read-only state");
      Assert (Save (Store, Value) = Ready, "save");
      Acknowledge (Value, 1);
      Old := Value;
      Again := Inspect (Renamed);
      Assert (Load (Second, Again) = Ready and then Again.Entries (1) = Value.Entries (1)
              and then Again.Place = Value.Place, "renamed anchor and geometry");
   end Check_Round_Trip;

   procedure Check_Invalid_Marks is
   begin
      declare
         Invalid : Mark := M;
         Unset : Snapshot;
      begin
         Assert (Save (Store, Unset) = Refused and then Load (Store, Unset) = Failed, "unverified digest");
         Assert (Delete (Second, Value) = Read_Only, "reader cannot delete");
         Assert (not Put (Again, M, 9), "edit outside list");
         Invalid.Body_Text := To_Unbounded_String ([1 .. 4097 => 'n']);
         Assert (not Put (Again, Invalid) and then not Put (Again, Invalid, 1)
                 and then Again.Entries (1) = Old.Entries (1), "reject oversized note atomically");
         Invalid := M;
         Invalid.Boxes (1).Page := 2;
         Assert (not Put (Again, Invalid), "outside page");
         Invalid := M;
         Invalid.Label := To_Unbounded_String ([1 => Character'Val (255)]);
         Assert (not Put (Again, Invalid), "invalid UTF-8 label");
         Invalid := M;
         Invalid.Boxes.Clear;
         Assert (not Put (Again, Invalid), "empty highlight");
      end;
   end Check_Invalid_Marks;

   procedure Check_Exports is
   begin
      Assert (Export (Store, Value, Original, Output & ASCII.NUL & ".json", False, True, True) = Refused
              and then not D.Exists (Output), "embedded null in target");
      Assert (Export (Store, Value, Original, Output, False, False, True) = Ready, "json");
      declare
         JSON : Jsonlib.Documents.Document;
         Error : Jsonlib.Errors.Error_Info;
      begin
         Jsonlib.Parsers.Parse (To_String (F.Read (Output)), JSON, Error);
         Assert (not Jsonlib.Errors.Failed (Error) and then JSON.Length (JSON.Member (JSON.Root, "marks")) = 1
                 and then JSON.As_String (JSON.Member (JSON.Root, "fingerprint")) = Value.Digest, "export parsed");
      end;
      Assert (Export (Store, Value, Original, Output, False, False, True) = Exists, "overwrite");
      Assert (Export (Store, Value, Original, Output, False, True, True) = Ready, "confirmed");
      Assert (Export (Store, Value, Original, Original, False, True, True) = Refused, "source");
      Assert (Export (Store, Value, Original, MD, True, False, True) = Ready
              and then Index (F.Read (MD), "\[link\]") > 0, "escaped markdown");
      Assert (Index (F.Read (MD), "Color 2") > 0, "exported highlight color");
      Assert (Inspect (Original).Digest = Value.Digest, "unchanged source");
   end Check_Exports;

   procedure Check_Recovery is
   begin
      declare
         Path : constant String := Dir & "/" & Value.Digest & ".json";
      begin
         Assert (Export (Store, Value, Original, Path, False, True, True) = Refused, "private destination");
         declare
            Broken : Snapshot := Value;
         begin
            Broken.Entries (1).Created := "2026-02-31 00:00:00";
            Assert (Save (Store, Broken) = Refused, "invalid calendar date");
         end;
         Assert (F.Write (Path, "{", True) and then Load (Store, Value) = Recovered
                 and then Value.Entries (1).Color = 0, "recover last good");
         Assert (F.Write (Path, "{""schema"":2}", True) and then Load (Store, Value) = Incompatible
                 and then Save (Store, Value) = Incompatible, "future schema");
         Assert (Delete (Store, Value) = Ready and then not D.Exists (Path) and then not D.Exists (Path & ".bak"),
                 "delete state only");
         Assert (Save (Store, Value) = Conflict, "missing base");
         Value := Inspect (Original);
         Assert (F.Write (Path, "{}") and then Load (Store, Value) = Damaged, "incomplete schema");
         Assert (F.Write (Path & ".bak", "[]") and then Load (Store, Value) = Damaged, "invalid backup");
         Assert (Delete (Store, Value) = Ready, "discard corrupt data");
         Value.Encrypted := True;
         Assert (Put (Value, M) and then Save (Store, Value) = Ready and then Index (F.Read (Path), "Reader") = 0,
                 "no automatic protected quotes");
         Assert (Export (Store, Value, Original, Output, False, True, False) = Refused, "restricted export");
         Assert (not F.Write ("", "data"), "empty destination");
         Assert (not F.Write (Temp & "/missing/file", "data"), "storage failure");
      end;
   end Check_Recovery;

begin

   Check_Round_Trip;

   Check_Invalid_Marks;
   M.Color := 2;
   Assert (Put (Value, M, 1) and then Value.Entries (1).Id = Old.Entries (1).Id, "edit");
   Acknowledge (Value, 1);
   Assert (Value.Saved < Value.Revision and then Save (Store, Value) = Ready, "stale acknowledgement");
   Acknowledge (Value, 2);
   Remove (Old, 1);
   Assert (Save (Store, Old) = Conflict, "stale writer");
   Again.Repair := not Again.Repair;
   Assert (Load (Store, Again) = Incompatible, "different repair policy");
   Again := Inspect (Root & "tests/fixtures/mixed.pdf");
   Assert (Load (Store, Again) = Missing and then Again.Entries.Is_Empty, "changed bytes");
   Check_Exports;

   Check_Recovery;
   Config.Recent.Append (Original);
   Assert (not Settings.Save (Store, Config), "duplicate recent paths");
   Config.Recent.Clear;
   Assert (Settings.Save (Store, Config)
           and then Index (F.Read (Dir & "/settings.toml.bak"), Original) = 0, "forget recent backup");
   Assert (F.Write (Dir & "/settings.toml", "schema = 2", True)
           and then not Settings.Load (Store, Loaded) and then not Loaded.Writable
           and then not Settings.Save (Store, Loaded), "future preferences");
   S.Shutdown (App);
   D.Delete_Tree (Temp);
exception
   when others =>  --  AQ: audited exception boundary. Stop the session and remove its profile before propagating.
      S.Shutdown (App);
      if D.Exists (Temp) then
         D.Delete_Tree (Temp);
      end if;
      raise;
end State_Checks;
