--  Arithmetic for shared work reservations and bounded image transfers.
package Viewer_Limits with Pure, SPARK_Mode is
   --  Process-wide worker result reservation limit in bytes.
   Capacity : constant := 32 * 1024 * 1024;
   --  Number of reserved bytes.
   subtype Charge is Natural range 0 .. Capacity;
   --  Largest accepted square preview.
   subtype Edge_Size is Positive range 1 .. 2048;
   --  Check before adding a request to the shared budget.
   --  @param Used Bytes already owned.
   --  @param Amount Proposed allocation.
   --  @return True when the sum fits the reservation ceiling.
   function Fits (Used, Amount : Charge) return Boolean is (Amount <= Capacity - Used)
     with Post => Fits'Result = (Used + Amount <= Capacity);
   --  Account one admitted request.
   --  @param Used Already reserved.
   --  @param Amount Request charge.
   --  @return Updated total.
   function Reserve (Used, Amount : Charge) return Charge is (Used + Amount)
     with Pre => Fits (Used, Amount), Post => Reserve'Result >= Used and then Reserve'Result - Used = Amount;
   --  Retire an owned reservation.
   --  @param Used Current total.
   --  @param Amount Released bytes.
   --  @return Remaining charge.
   function Release (Used, Amount : Charge) return Charge is (Used - Amount)
     with Pre => Amount <= Used, Post => Release'Result + Amount = Used;
   --  Bound library raster and frame-thread transfer copies together.
   --  @param Edge Maximum width and height in pixels.
   --  @return Reservation in bytes.
   function Preview (Edge : Edge_Size) return Charge is (8 * Edge * Edge)
     with Post => Preview'Result / 8 = Edge * Edge;
   --  Edge of one square render tile in pixels.
   Tile_Edge : constant := 512;
   --  Bound one tile job until its delivery completes. Every delivery makes a
   --  frame-thread transfer copy; a tile not served from the cache also owns a
   --  new raster, as Preview counts both, and an allowance when it compiles a
   --  display list. The list's real size is bounded by the pdflib resource
   --  profile, not by this charge.
   --  @param Cached True when the tile cache already holds the raster.
   --  @param Compiles True when the job builds a new display list.
   --  @return Reservation in bytes.
   function Tile (Cached, Compiles : Boolean) return Charge is
     (if Cached then 4 * Tile_Edge * Tile_Edge
      else Preview (Tile_Edge) + (if Compiles then 1_048_576 else 0))
     with Post => Tile'Result >= 4 * Tile_Edge * Tile_Edge;
end Viewer_Limits;
