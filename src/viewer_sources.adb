with Ada.Streams;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with Ada.Unchecked_Deallocation;
with Hostkit.Descriptors;
with Hostkit.Fs;
with Hostkit.Metadata;

package body Viewer_Sources is
   package FD renames Hostkit.Descriptors;
   package Meta renames Hostkit.Metadata;
   use type FD.Transfer_Outcome, Meta.Entry_Identity, Meta.Entry_Revision, Meta.Identity_Field;
   use type Hostkit.Fs.Entry_Kind, Pdflib.Byte_Count;

   protected type Gate is
      entry Enter;
      procedure Leave;
   private
      Busy : Boolean := False;
   end Gate;

   protected body Gate is
      entry Enter when not Busy is
      begin
         Busy := True;
      end Enter;

      procedure Leave is
      begin
         Busy := False;
      end Leave;
   end Gate;

   type State is limited record
      Handle : FD.Descriptor := FD.Invalid;
      Path : Ada.Strings.Unbounded.Unbounded_String;
      ID : Meta.Entry_Identity;
      Revision : Meta.Entry_Revision;
      Invalidated : Boolean := False with Atomic;
      Lock : Gate;
   end record;
   procedure Free is new Ada.Unchecked_Deallocation (State, State_Access);

   procedure Close (Item : in out File) is
   begin
      if Item.Data /= null then
         FD.Close (Item.Data.Handle);
         Free (Item.Data);
      end if;
   end Close;

   overriding procedure Finalize (Item : in out File) is
   begin
      Close (Item);
   end Finalize;

   overriding function Current (Item : File) return Boolean is
      S : constant State_Access := Item.Data;
   begin
      if S = null or else S.Invalidated then
         return False;
      end if;
      declare
         Path : constant String := Ada.Strings.Unbounded.To_String (S.Path);
      begin
         if FD.Identity_Of (S.Handle) /= S.ID or else Meta.Entry_Identity_Of (Path) /= S.ID
           or else Meta.Entry_Revision_Of (Path) /= S.Revision or else Meta.Entry_Identity_Of (Path) /= S.ID
         then
            S.Invalidated := True;
         end if;
         return not S.Invalidated;
      end;
   end Current;

   procedure Acquire (Item : in out File; Path : String; Result : out Pdflib.Status) is
   begin
      if Item.Data /= null then
         Result := Pdflib.Invalid_State;
         return;
      elsif Path'Length not in 1 .. 32_768 or else Ada.Strings.Fixed.Index (Path, String'(1 => ASCII.NUL)) /= 0 then
         Result := Pdflib.Invalid_Argument;
         return;
      end if;
      Result := Pdflib.IO_Error;
      if Hostkit.Fs.Kind_Of (Path) /= Hostkit.Fs.Ordinary_File_Entry or else Hostkit.Fs.Is_Link (Path) then
         return;
      end if;
      Item.Data := new State;
      declare
         S : State renames Item.Data.all;
      begin
         S.Path := Ada.Strings.Unbounded.To_Unbounded_String (Path);
         S.ID := Meta.Entry_Identity_Of (Path);
         S.Revision := Meta.Entry_Revision_Of (Path);
         if not S.ID.Available or else not S.Revision.Available
           or else S.Revision.Size > Meta.Identity_Field (Pdflib.Byte_Count'Last)
           or else not FD.Open_File (Path, FD.Open_Read_For_Following, S.Handle)
           or else not Item.Current
         then
            Close (Item);
            return;
         end if;
      exception
         when others =>  --  AQ: audited exception boundary. Close the acquired source and propagate.
            Close (Item);
            raise;
      end;
      Result := Pdflib.Success;
   end Acquire;

   overriding function Length (Item : File) return Pdflib.Byte_Count is
     (if Item.Data = null then 0 else Pdflib.Byte_Count (Item.Data.Revision.Size));

   overriding procedure Read_At
     (Item : in out File; Offset : Pdflib.Byte_Count; Buffer : out Pdflib.Byte_Array; OK : out Boolean)
   is
      use type Ada.Streams.Stream_Element_Offset;
      Last : Ada.Streams.Stream_Element_Offset;
      S : constant State_Access := Item.Data;
   begin
      OK := False;
      if S = null or else Buffer'Length not in 1 .. 65_536 or else Offset > Item.Length
        or else Pdflib.Byte_Count (Buffer'Length) > Item.Length - Offset
      then
         return;
      end if;
      S.Lock.Enter;
      declare
         Raw : Ada.Streams.Stream_Element_Array (1 .. Buffer'Length) with Import, Address => Buffer'Address;
      begin
         OK := Item.Current and then FD.Set_Position (S.Handle, Long_Long_Integer (Offset))
           and then FD.Read (S.Handle, Raw, Last) = FD.Transfer_Ok and then Last = Raw'Last and then Item.Current;
         if not OK then
            S.Invalidated := True;
         end if;
      exception
         when others =>  --  AQ: audited exception boundary. Invalidate the source and unlock before propagating.
            S.Invalidated := True;
            S.Lock.Leave;
            raise;
      end;
      S.Lock.Leave;
   end Read_At;
end Viewer_Sources;
