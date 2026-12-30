with Ada.Calendar;
with Ada.Strings.Unbounded;
with Ada.Containers.Indefinite_Vectors;
with Ada.Containers.Vectors;

--  Single-directory PDF picker adapted from Books.
package Viewer_Chooser is
   --  Selected paths or displayed filenames.
   package Paths is new Ada.Containers.Indefinite_Vectors (Positive, String);
   --  What is known of an entry besides its name, as Files' Details columns show it.
   --  @field Size A PDF's size in bytes, or -1 for a folder or a size that could not be read.
   --  @field Dated Whether Modified was read.
   --  @field Modified When the entry last changed.
   type Fact is record
      Size : Long_Long_Integer := -1;
      Dated : Boolean := False;
      Modified : Ada.Calendar.Time := Ada.Calendar.Time_Of (2000, 1, 1);
   end record;
   --  An entry's facts, in the order of its name.
   package Fact_Vectors is new Ada.Containers.Vectors (Positive, Fact);
   --  The column the entries are sorted by.
   --  @enum By_Name The name.
   --  @enum By_Size The size, the smallest first.
   --  @enum By_Modified The time last changed, the oldest first.
   type Sort_Key is (By_Name, By_Size, By_Modified);
   --  Where the chooser has been and how it sorts, kept from one folder to the next.
   --  @field Back The folders Back returns to, the latest last.
   --  @field Forward The folders Forward goes on to, the next last.
   --  @field Key The column sorted by.
   --  @field Ascending Whether the sort goes up, or down.
   --  @field Typed The name typed in the name field.
   type Navigation is record
      Back, Forward : Paths.Vector;
      Key : Sort_Key := By_Name;
      Ascending : Boolean := True;
      Typed : Ada.Strings.Unbounded.Unbounded_String;
   end record;
   --  A bounded directory snapshot.
   --  @field Folder Absolute folder name.
   --  @field Names Parent, folders and PDFs.
   --  @field Facts Each name's size and time.
   --  @field Selected One-based selection or zero.
   --  @field Partial Directory exceeded the scan limit.
   --  @field Failed Directory was unreadable.
   --  @field Nav Where the chooser has been, and how it sorts; Browse leaves it alone.
   type Listing is record
      Folder : Ada.Strings.Unbounded.Unbounded_String;
      Names : Paths.Vector;
      Facts : Fact_Vectors.Vector;
      Selected : Natural := 0;
      Partial, Failed : Boolean := False;
      Nav : Navigation;
   end record;
   --  Sort the entries by Value.Nav's column and direction: the parent first, then the folders, then the PDFs, as
   --  Files keeps folders first; equal ones by name. The selected entry stays selected.
   --  @param Value The listing.
   procedure Sort (Value : in out Listing);
   --  Sort by Key: going up, or the other way when it is already sorted up by it.
   --  @param Value The listing.
   --  @param Key The column whose heading was clicked.
   procedure Sort_By (Value : in out Listing; Key : Sort_Key);
   --  Note that the chooser leaves the folder shown for another: Back returns to it, and Forward is forgotten.
   --  @param Value The listing.
   procedure Visit (Value : in out Listing);
   --  Step back or forward through the folders visited.
   --  @param Value The listing.
   --  @param Ahead Forward, or Back.
   --  @param Path The folder to show, or "" when there is none that way.
   procedure Step (Value : in out Listing; Ahead : Boolean; Path : out Ada.Strings.Unbounded.Unbounded_String);
   --  Select the first entry whose shown name starts with Value.Nav.Typed, whatever the case.
   --  @param Value The listing.
   procedure Seek_Typed (Value : in out Listing);
   --  An entry's name as the list shows it: a folder without its slash, the parent as "..".
   --  @param Name The entry's name.
   --  @return The name shown.
   function Shown_Name (Name : String) return String is
     (if Name = "../" then ".." elsif Name /= "" and then Name (Name'Last) = '/' then Name (Name'First .. Name'Last - 1)
      else Name);
   --  Inspect only the requested directory without recursion. The entries come sorted by name; Nav is kept.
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
