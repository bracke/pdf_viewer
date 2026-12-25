with Ada.Calendar;
with Ada.Directories;
with Ada.Unchecked_Deallocation;
package body Viewer_SyncTeX.Loader is
   use Ada.Strings.Unbounded;
   use type Ada.Calendar.Time;
   type Index_Access is access Index;
   procedure Free is new Ada.Unchecked_Deallocation (Index, Index_Access);

   function Stamp (Path : String) return Ada.Calendar.Time is
     (if Path /= "" and then Ada.Directories.Exists (Path) then Ada.Directories.Modification_Time (Path)
      else Ada.Calendar.Time_Of (1901, 1, 1));

   protected Store is
      --  Claim the records for Path as it was at When_Read.
      procedure Begin_Load (Path : String; When_Read : Ada.Calendar.Time);
      --  Give up a claim the busy worker could not take.
      procedure Abandon;
      --  Replace the records with those of Path.
      procedure Publish (Path : String; Data : in out Index_Access; Outcome : State);
      function Current (Path : String; When_Read : Ada.Calendar.Time; Known : out Boolean) return State;
      function Inverse (Path : String; Place : Location) return Source;
      function Forward (Path, File : String; Line : Positive) return Location;
   private
      Owner : Unbounded_String;
      Read_At : Ada.Calendar.Time := Ada.Calendar.Time_Of (1901, 1, 1);
      Status : State := Absent;
      Records : Index_Access;
   end Store;

   protected body Store is
      procedure Begin_Load (Path : String; When_Read : Ada.Calendar.Time) is
      begin
         Owner := To_Unbounded_String (Path);
         Read_At := When_Read;
         Status := Loading;
         Free (Records);
      end Begin_Load;

      procedure Abandon is
      begin
         Owner := Null_Unbounded_String;
         Status := Absent;
      end Abandon;

      procedure Publish (Path : String; Data : in out Index_Access; Outcome : State) is
      begin
         if Owner = Path then
            Free (Records);
            Records := Data;
            Data := null;
            Status := Outcome;
         else
            Free (Data);
         end if;
      end Publish;

      function Current (Path : String; When_Read : Ada.Calendar.Time; Known : out Boolean) return State is
      begin
         Known := Owner = Path and then (Status = Loading or else Read_At = When_Read);
         return Status;
      end Current;

      function Inverse (Path : String; Place : Location) return Source is
        (if Owner = Path and then Status = Ready and then Records /= null
         then Viewer_SyncTeX.Inverse (Records.all, Place) else (others => <>));

      function Forward (Path, File : String; Line : Positive) return Location is
        (if Owner = Path and then Status = Ready and then Records /= null
         then Viewer_SyncTeX.Forward (Records.all, File, Line) else (others => <>));
   end Store;

   task Worker is
      entry Start (Pdf_Path : String);
   end Worker;

   task body Worker is
      Path : Unbounded_String;
   begin
      loop
         select
            accept Start (Pdf_Path : String) do
               Path := To_Unbounded_String (Pdf_Path);
            end Start;
         or
            terminate;
         end select;
         declare
            Side : constant String := Sidecar (To_String (Path));
            Data : Index_Access := (if Side = "" then null else new Index);
            Valid : Boolean := False;
         begin
            if Data /= null then
               Load (Side, Data.all, Valid);
               if not Valid then
                  Free (Data);
               end if;
            end if;
            Store.Publish (To_String (Path), Data, (if Side = "" then Absent elsif Valid then Ready else Failed));
         exception
            when others =>  --  AQ: audited exception boundary. A bad file must not end the worker.
               Free (Data);
               Store.Publish (To_String (Path), Data, Failed);
         end;
      end loop;
   end Worker;

   function Request (Pdf_Path : String) return State is
      When_Read : constant Ada.Calendar.Time := Stamp (Sidecar (Pdf_Path));
      Known : Boolean;
      Now : constant State := Store.Current (Pdf_Path, When_Read, Known);
   begin
      if Known then
         return Now;
      end if;
      Store.Begin_Load (Pdf_Path, When_Read);
      select
         Worker.Start (Pdf_Path);
      else
         Store.Abandon;
      end select;
      return Loading;
   end Request;

   function Inverse (Pdf_Path : String; Place : Location) return Source is (Store.Inverse (Pdf_Path, Place));

   function Forward (Pdf_Path, File : String; Line : Positive) return Location is
     (Store.Forward (Pdf_Path, File, Line));
end Viewer_SyncTeX.Loader;
