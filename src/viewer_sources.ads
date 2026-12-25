private with Ada.Finalization;
with Pdflib.Inputs;

--  Own a read-only regular file for checked random access by pdflib.
package Viewer_Sources is
   --  One held descriptor. Acquire and Close require exclusive ownership.
   --  The file must outlive the borrowing document and every query.
   type File is limited new Pdflib.Inputs.Reader with private;

   --  Acquire a fresh regular file. Reject links and unverifiable versions.
   --  @param Item Closed file.
   --  @param Path Caller-authorized local path.
   --  @param Result Success, Invalid_State, Invalid_Argument or IO_Error.
   procedure Acquire (Item : in out File; Path : String; Result : out Pdflib.Status);

   --  Release a file after its borrowing document closes. Idempotent.
   --  @param Item Sole owner.
   procedure Close (Item : in out File);

   --  Return the original length, or zero when closed.
   --  @param Item File to measure.
   --  @return Original byte count, zero when closed.
   overriding function Length (Item : File) return Pdflib.Byte_Count;

   --  Compare the held descriptor and named entry with the original version.
   --  Any observed change permanently invalidates the open file.
   --  @param Item File to validate.
   --  @return True only for a verified current version.
   overriding function Current (Item : File) return Boolean;

   --  Serialize one bounded seek and read. Verify the version on both sides.
   --  @param Item Acquired source.
   --  @param Offset Zero-based position.
   --  @param Buffer Nonempty destination of at most 65536 bytes.
   --  @param OK False on invalid extent, short read or version change.
   overriding procedure Read_At
     (Item : in out File; Offset : Pdflib.Byte_Count; Buffer : out Pdflib.Byte_Array; OK : out Boolean);

private
   type State;
   type State_Access is access State;
   type File is limited new Ada.Finalization.Limited_Controlled and Pdflib.Inputs.Reader with record
      Data : State_Access;
   end record;
   --  Release the descriptor if still held.
   --  @param Item File leaving scope.
   overriding procedure Finalize (Item : in out File);
end Viewer_Sources;
