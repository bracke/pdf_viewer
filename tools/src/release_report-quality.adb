with Jsonlib.Documents; use Jsonlib.Documents;
with Jsonlib.Errors;
with Jsonlib.Parsers;
with Hostkit.Fs;
separate (Release_Report)
procedure Quality is
   Root : constant String := Ada.Directories.Current_Directory;
   Binary : constant String := Tool ("ADA_QUALITY", "../ada_quality/bin/ada-quality");
   Policy : constant String := Tool ("ADA_QUALITY_POLICY", "../ada_quality/quality-policy.toml");
   Directory : constant String := (if Validate then Hostkit.Fs.Create_Temporary_Directory ("viewer-quality") else "");
   Database : constant String := Directory & "/quality.db";
   Report : constant String := "obj/quality_measurement.log";
   type Indicator is
     (STR_01, STR_02, STR_03, STR_04, STR_05, BLD_01, BLD_02, BLD_03, BLD_04,
      TST_01, TST_02, TST_03, TST_04, SRC_01, SRC_02, SRC_03, SRC_04, SRC_05, SRC_06,
      DOC_01, DOC_02, DOC_03, DEP_01, DEP_02, DEP_03, SEC_01, SEC_02, SEC_03,
      REL_01, REL_02, REL_03, REL_04, PRF_01);
   function Compliant return Boolean is
      Seen : array (Indicator) of Boolean := [others => False];
      D : Document;
      Error : Jsonlib.Errors.Error_Info;
      Outcomes, Item, Assessment, Results : Node;
      function Text (Object : Node; Name : String) return String is
        (D.As_String (D.Member (Object, Name)));
      function Read_Assessment return Boolean is
      begin
         Jsonlib.Parsers.Parse (Read_Raw_File (Report), D, Error, (Max_Length => 16_777_216, others => <>));
         if Jsonlib.Errors.Failed (Error) or else Text (D.Root, "kind") /= "assessment-batch"
           or else D.As_Integer (D.Member (D.Root, "schema_version")) /= 1
         then
            return False;
         end if;
         Outcomes := D.Member (D.Root, "outcomes");
         if D.Length (Outcomes) /= 1 then
            return False;
         end if;
         Item := D.Element (Outcomes, 1);
         Assessment := D.Member (Item, "assessment");
         if Text (Item, "status") /= "completed" or else Text (Assessment, "project_path") /= Root
           or else Text (Assessment, "status") /= "ASSESSMENT_COMPLETED"
         then
            return False;
         end if;
         Results := D.Member (Assessment, "results");
         return True;
      end Read_Assessment;
   begin
      if not Read_Assessment then
         return False;
      end if;
      for I in 1 .. D.Length (Results) loop
         declare
            R : constant Node := D.Element (Results, I);
            Name : String := Text (R, "indicator");
            Applicable : constant Boolean := D.As_Boolean (D.Member (R, "applicable"));
         begin
            if Name'Length /= 6 or else Name (Name'First + 3) /= '-'
              or else Text (R, "execution") /= (if Applicable then "succeeded" else "not-applicable")
              or else Text (R, "compliance") /= (if Applicable then "pass" else "not-applicable")
            then
               return False;
            end if;
            Name (Name'First + 3) := '_';
            declare
               Id : constant Indicator := Indicator'Value (Name);
            begin
               if Seen (Id) or else (not Applicable and then Id in TST_03 | PRF_01 | DEP_02) then
                  return False;
               end if;
               Seen (Id) := True;
            end;
         end;
      end loop;
      return (for all Present of Seen => Present);
   exception
      when Kind_Error | Constraint_Error | Name_Error | Use_Error | Device_Error | End_Error | Data_Error =>
         return False;
   end Compliant;
begin
   if Validate and then Directory = "" then
      Gate ("quality_measurement", "failed", "cannot create private quality database");
      return;
   end if;
   Probe ("quality_init", ".", Binary, Arguments ([Argument ("database"), Argument ("init"),
          Argument ("--database"), Argument (Database)]), True);
   Probe ("quality_discovery", ".", Binary, Arguments ([Argument ("project"), Argument ("discover"),
          Argument (Root), Argument ("--database"), Argument (Database), Argument ("--json")]), True);
   Probe ("quality_register", ".", Binary, Arguments ([Argument ("project"), Argument ("add"),
          Argument (Root), Argument ("--database"), Argument (Database)]), True);
   if Validate and then File_Exists (Report) then
      Ada.Directories.Delete_File (Report);
   end if;
   Probe ("quality_measurement", ".", Binary, Arguments ([Argument ("check"), Argument ("--all"),
          Argument ("--database"), Argument (Database), Argument ("--policy"), Argument (Policy),
          Argument ("--json")]), True);
   Gate ("quality_compliance", (if not Validate then "unverified"
         elsif File_Exists (Report) and then Compliant then "passed" else "failed"), Report);
   Probe ("improve_projects", ".", Tool ("IMPROVE", "../improve/bin/improve"),
          Arguments ([Argument ("projects"), Argument ("--format"), Argument ("json"),
                     Argument ("--database"), Argument (Database)]), True);
   Probe ("quality_manager", Tool ("QUALITY_MANAGER_DIR", "../quality_manager"), "./bin/quality-manager",
          Arguments ([Argument ("--format"), Argument ("json"), Argument ("doctor")]), True);
   if Validate then
      Ada.Directories.Delete_Tree (Directory);
   end if;
exception
   when Name_Error | Use_Error | Device_Error =>
      Gate ("quality_setup", "failed", "quality database or tool failure");
end Quality;
