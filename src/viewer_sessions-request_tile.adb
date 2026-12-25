separate (Viewer_Sessions)
procedure Request_Tile
  (App : in out Controller; Id : Session_Id; Request : Tile_Request; Result : out Pdflib.Status;
   Background : Boolean := False)
is
   S : constant State_Access := App.Data;
   Info : constant Snapshot := Inspect (App, Id);
   Key : constant Content_Key :=
     (Id, Info.Version.Document, Info.Version.Configuration, Request.Page, Request.Mode,
      (if Request.Reduced then 96.0 * Request.Factor * Request.Scale / 72.0 else 0.0));
   J : Job;
   function Same_Request (A : Job) return Boolean is
     (A /= null and then A.Version = Info.Version and then A.Tile /= null and then A.Tile.Request = Request);
   procedure Find_Cached_Tile is
   begin
      for P of S.Tiles loop
         if P /= null and then P.Key = Key and then P.Request = Request then
            J.Tile := P;
            P.Refs := P.Refs + 1;
            P.Age := S.Clock;
            J.Cached := True;
            S.Tile_Hits := S.Tile_Hits + 1;
            exit;
         end if;
      end loop;
   end Find_Cached_Tile;

begin
   Result := Invalid_State;
   if not Allowed (App, Id, Read_Page) then
      return;
   elsif Request.Page > Info.Pages then
      Result := Invalid_Argument;
      return;
   end if;
   for A of S.Active loop
      if Same_Request (A) then
         Result := Success;
         return;
      end if;
   end loop;
   S.Clock := S.Clock + 1;
   J := new Work;
   J.Version := Info.Version;
   J.Page := Request.Page;
   J.Background := Background;
   J.Owner := S.List (Find (S, Id)).Owner;
   J.Owner.References := J.Owner.References + 1;
   Find_Cached_Tile;
   if J.Tile = null then
      J.Tile := new Pixels;
      J.Tile.Key := Key;
      J.Tile.Request := Request;
      for P of S.Lists loop
         if P /= null and then P.Key = Key then
            J.Content_Item := P;
            P.Refs := P.Refs + 1;
            P.Age := S.Clock;
            J.Reuse := True;
            S.List_Hits := S.List_Hits + 1;
            exit;
         end if;
      end loop;
      if J.Content_Item = null then
         J.Content_Item := new Content;
         J.Content_Item.Key := Key;
      end if;
   end if;
   --  Every delivery copies the tile on the frame thread; a new tile also owns
   --  its raster and, without a reusable display list, the list it compiles.
   J.Charge := Viewer_Limits.Tile (Cached => J.Cached, Compiles => not J.Cached and then not J.Reuse);
   Submit (S, J, Result);
exception
   when Storage_Error =>
      if J /= null then
         Release (S, J);
      end if;
      Result := Resource_Limit_Exceeded;
end Request_Tile;
