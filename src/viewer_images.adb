with Ada.Containers;
package body Viewer_Images is
   use Viewer_Sessions;
   use Pdflib;
   use type Rendering.Pixel_Format, Pdflib.Byte;
   function Find (Store : Cache; Version : Stamp; Request : Tile_Request) return Natural is
   begin
      for I in Slots'Range loop
         declare
            E : Slot renames Store.Values (I);
         begin
            if E.Age > 0 and then E.Version.Id = Version.Id and then E.Version.Document = Version.Document
              and then E.Version.Configuration = Version.Configuration and then E.Request = Request
            then
               return I;
            end if;
         end;
      end loop;
      return 0;
   end Find;

   procedure Darken (Pixels : in out Pdflib.Byte_Array) is
      I : Natural := Pixels'First;
   begin
      while I + 3 <= Pixels'Last loop
         declare
            R : constant Integer := Integer (Pixels (I));
            G : constant Integer := Integer (Pixels (I + 1));
            B : constant Integer := Integer (Pixels (I + 2));
            Shift : constant Integer :=
              255 - Integer'Max (R, Integer'Max (G, B)) - Integer'Min (R, Integer'Min (G, B));
         begin
            Pixels (I) := Byte (R + Shift);
            Pixels (I + 1) := Byte (G + Shift);
            Pixels (I + 2) := Byte (B + Shift);
         end;
         I := I + 4;
      end loop;
   end Darken;

   procedure Put
     (Store : in out Cache; Version : Viewer_Sessions.Stamp; Request : Viewer_Sessions.Tile_Request;
      Surface : Pdflib.Rendering.Surface; Outcome : Pdflib.Status; Result : out Pdflib.Status;
      Dark : Boolean := False)
   is
      Index : Natural := Find (Store, Version, Request);
      Raw : Guikit.Draw.Byte_Vectors.Vector;
      function Valid_Pixels return Boolean is
        (not Surface.Is_Empty and then Surface.Width <= 512 and then Surface.Height <= 512
         and then Surface.Stride = Surface.Width * 4 and then Surface.Format = Rendering.RGBA8_Premultiplied);
      function Matches_Area return Boolean is
        (Request.Column <= Integer'Last / 512 and then Request.Row <= Integer'Last / 512
         and then Surface.Area.X = Request.Column * 512 and then Surface.Area.Y = Request.Row * 512);
   begin
      Result := Invalid_Argument;
      if Outcome not in Success | Incomplete_Rendering or else Version.Id = 0
        or else not Valid_Pixels or else not Matches_Area
      then
         return;
      end if;
      Store.Clock := Store.Clock + 1;
      if Index /= 0 then
         Store.Values (Index).Age := Store.Clock;
         Result := Success;
         return;
      end if;
      Index := 1;
      for I in Slots'Range loop
         if Store.Values (I).Age < Store.Values (Index).Age then
            Index := I;
         end if;
      end loop;
      Raw.Reserve_Capacity (Ada.Containers.Count_Type (Surface.Height * Surface.Stride));
      declare
         Data : Byte_Array := Surface.Bytes;
      begin
         if Dark then
            Darken (Data);
         end if;
         for I in Data'Range loop
            if (I - Data'First) mod 4 = 3 and then Data (I) /= 255 then
               return;
            end if;
            Raw.Append (Data (I));
         end loop;
      end;
      Store.Values (Index) := (Store.Clock, Version, Request, Surface.Width, Surface.Height,
                               Guikit.Shared_Bytes.To_Shared (Raw), Outcome);
      Result := Success;
   exception
      when Storage_Error => Result := Resource_Limit_Exceeded;
   end Put;

   procedure Emit
     (Store : in out Cache; Version : Viewer_Sessions.Stamp; Request : Viewer_Sessions.Tile_Request;
      X, Y : Integer; Clip : Guikit.Draw.Image_Rectangle; Commands : in out Guikit.Draw.Image_Quad_Vectors.Vector;
      Result : out Pdflib.Status)
   is
      I : constant Natural := Find (Store, Version, Request);
   begin
      Result := Invalid_State;
      if I /= 0 then
         declare
            E : Slot renames Store.Values (I);
         begin
            Store.Clock := Store.Clock + 1;
            E.Age := Store.Clock;
            Commands.Append (Guikit.Draw.Image_Quad'(E.Data, E.Width, E.Height, (X, Y, E.Width, E.Height), Clip));
            Result := E.Outcome;
         end;
      end if;
   end Emit;

   procedure Retire (Store : in out Cache; Id : Viewer_Sessions.Session_Id) is
   begin
      for E of Store.Values loop
         if E.Version.Id = Id then
            E := (others => <>);
         end if;
      end loop;
   end Retire;
end Viewer_Images;
