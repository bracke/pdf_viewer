with Ada.Strings.Unbounded;
with Ada.Containers.Indefinite_Vectors;

--  Single-directory PDF picker adapted from Books.
package Viewer_Chooser is
   --  Selected paths or displayed filenames.
   package Paths is new Ada.Containers.Indefinite_Vectors (Positive, String);
   --  A bounded directory snapshot.
   --  @field Folder Absolute folder name.
   --  @field Names Parent, folders and PDFs.
   --  @field Selected One-based selection or zero.
   --  @field Partial Directory exceeded the scan limit.
   --  @field Failed Directory was unreadable.
   type Listing is record
      Folder : Ada.Strings.Unbounded.Unbounded_String;
      Names : Paths.Vector;
      Selected : Natural := 0;
      Partial, Failed : Boolean := False;
   end record;
   --  Inspect only the requested directory without recursion.
   --  @param Value Resulting snapshot.
   --  @param Path Directory to enumerate.
   procedure Browse (Value : in out Listing; Path : String);
   --  Whether a folder is a root, which has no parent.
   --  @param Folder Full folder name.
   --  @return True for "/", "C:\" or a share such as "\\server\share\".
   function Is_Root (Folder : String) return Boolean;
   --  Expand a displayed name.
   --  @param Value Current folder listing.
   --  @param Name Selected item.
   --  @return Local path.
   function Resolve (Value : Listing; Name : String) return String;
   --  Compute the first visible row for a selection.
   --  @param Value Current folder listing.
   --  @param Rows How many rows fit.
   --  @return One-based row index, so the selection is among the rows shown.
   function First (Value : Listing; Rows : Positive) return Positive;
end Viewer_Chooser;
