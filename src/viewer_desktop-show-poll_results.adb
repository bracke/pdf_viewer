separate (Viewer_Desktop.Show)
procedure Poll_Results is
   Back : constant Positive := This;

   procedure Thumbnail (Version : Stamp; Page, Width, Height : Positive; Data : Byte_Array) is
   begin
      Switch_To (Owner (Version.Id));
      Receive_Thumbnail (Version, Page, Width, Height, Data);
      Switch_To (Back);
   end Thumbnail;

   procedure Tile
     (Version : Stamp; Request : Tile_Request; Page : Pages.Page_Descriptor;
      Mapping : Viewer_Layout.Placement; Image : Rendering.Surface;
      Outcome : Pdflib.Status; Quality : Diagnostics.Quality_Flags; Fixed : Boolean) is
   begin
      Switch_To (Owner (Version.Id));
      Display (Version, Request, Page, Mapping, Image, Outcome, Quality, Fixed);
      Switch_To (Back);
   end Tile;

   procedure Geometry (Version : Stamp; Page : Pages.Page_Descriptor) is
   begin
      Switch_To (Owner (Version.Id));
      Geometry_Ready (Version, Page);
      Switch_To (Back);
   end Geometry;

   procedure Details (Version : Stamp; Value : Viewer_Details.Panel) is
   begin
      Switch_To (Owner (Version.Id));
      Receive_Details (Version, Value);
      Switch_To (Back);
   end Details;

   procedure Missing (Version : Stamp; Page : Positive; Panel : Boolean) is
   begin
      Switch_To (Owner (Version.Id));
      Unavailable (Version, Page, Panel);
      Switch_To (Back);
   end Missing;

   procedure Text_Ready (Version : Stamp; Value : VT.Reply) is
   begin
      Switch_To (Owner (Version.Id));
      Receive_Text (Version, Value);
      Switch_To (Back);
   end Text_Ready;

   procedure Signed (Version : Stamp; Value : Viewer_Signatures.Lists.Vector; Partial : Boolean) is
   begin
      Switch_To (Owner (Version.Id));
      Receive_Signed (Version, Value, Partial);
      Switch_To (Back);
   end Signed;

   procedure Files_In (Version : Stamp; Value : Viewer_Attachments.Lists.Vector; Partial : Boolean) is
   begin
      Switch_To (Owner (Version.Id));
      Receive_Attached (Version, Value, Partial);
      Switch_To (Back);
   end Files_In;

   procedure Media_In (Version : Stamp; Value : Viewer_Media.Lists.Vector; Partial : Boolean) is
   begin
      Switch_To (Owner (Version.Id));
      Receive_Media (Version, Value, Partial);
      Switch_To (Back);
   end Media_In;

   procedure Layers_In (Version : Stamp; Value : Viewer_Layers.Lists.Vector; Partial : Boolean) is
   begin
      Switch_To (Owner (Version.Id));
      Receive_Layers (Version, Value, Partial);
      Switch_To (Back);
   end Layers_In;
begin
   Poll (App, Thumbnail'Access, Tile'Access, Geometry'Access, Details'Access, Missing'Access, Text_Ready'Access,
         Signed'Access, Files_In'Access, Media_In'Access, Layers_In'Access);
end Poll_Results;
