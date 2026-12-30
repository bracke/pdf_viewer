with Ada.Real_Time; use Ada.Real_Time;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Glfw.Input.Keys;
with Glfw.Windows;
with Guikit.Draw; use Guikit.Draw;
with Guikit.Fonts;
with Guikit.Shared_Bytes;
with Guikit.Text;
with Guikit.Vulkan;
with Hostkit.Resources;
with Interfaces;

package body Viewer_Window is

   function Interface_Font return String is
      Found : constant String := Guikit.Fonts.Default_Font_Path;
   begin
      return (if Found /= "" then Found else Hostkit.Resources.Beside_Executable ("share/fonts/DejaVuSansMono.ttf"));
   end Interface_Font;
   package GPU renames Guikit.Vulkan;
   package W renames Glfw.Windows;
   package K renames Glfw.Input.Keys;

   type Window is new W.Window with record
      Dirty : Boolean := True;
   end record;

   overriding procedure Refresh (Object : not null access Window);
   overriding procedure Key_Changed
     (Object : not null access Window; Key : K.Key; Scancode : K.Scancode; Action : K.Action; Mods : K.Modifiers);

   overriding procedure Refresh (Object : not null access Window) is
   begin
      Object.Dirty := True;
   end Refresh;

   overriding procedure Key_Changed
     (Object : not null access Window; Key : K.Key; Scancode : K.Scancode; Action : K.Action; Mods : K.Modifiers)
   is
      pragma Unreferenced (Scancode, Mods);
      use type K.Key, K.Action;
   begin
      if Key = K.Escape and then Action = K.Press then
         Object.Set_Should_Close (True);
      end if;
   end Key_Changed;

   function Show (Title, Welcome, Quit : String; Headless, Smoke : Boolean) return Boolean is
      use type GPU.Vulkan_Status, Glfw.Size;
      Font : Guikit.Text.Renderer;
      Primary : constant String := Interface_Font;
      Device : GPU.Vulkan_Renderer;
      Win : aliased Window;
      --  GLFW holds the reference only until Destroy, before Win leaves scope.
      Native : constant W.Window_Reference := W.Window (Win)'Unchecked_Access;
      Started, Presented : Boolean := False;
      Verified : Natural range 0 .. 5 := 0;
      Width, Height : Glfw.Size := 0;
      Deadline : constant Time := Clock + Seconds (20);
      function Solid (Level : Interfaces.Unsigned_8) return Guikit.Shared_Bytes.Bytes is
         Pixels : Byte_Vectors.Vector;
      begin
         if Smoke then
            for I in 1 .. 32 * 16 loop
               Pixels.Append (0);
               Pixels.Append (Level);
               Pixels.Append (0);
               Pixels.Append (255);
            end loop;
         end if;
         return Guikit.Shared_Bytes.To_Shared (Pixels);
      end Solid;

      Green : constant Guikit.Shared_Bytes.Bytes := Solid (255);
      Black : constant Guikit.Shared_Bytes.Bytes := Solid (0);

      function Frame (X, Y : Positive) return GPU.Submission_Batch is
         Background : Rectangle_Command_Vectors.Vector;
         Images : Image_Quad_Vectors.Vector;
         Labels : Text_Command_Vectors.Vector;
         procedure Label_At (Value : String; Row : Natural; Color : Render_Color) is
         begin
            Labels.Append (Text_Command'(X => 20, Y => Row, Width => Integer'Max (1, X - 40), Height => 24,
                                         Text => To_Unbounded_String (Value), Color => Color, others => <>));
         end Label_At;
      begin
         Background.Append (Rectangle_Command'(0, 0, X, Y, Canvas_Color));
         Background.Append (Rectangle_Command'(0, 0, X, 48, Toolbar_Color));
         Label_At (Title, 12, Text_Color);
         Label_At (Welcome, 80, Text_Color);
         Label_At (Quit, 112, Muted_Text_Color);
         if Smoke and then Verified /= 3 then
            declare
               Shift : constant Natural := (if Verified = 1 then 4 else 0);
               Fill : constant Guikit.Shared_Bytes.Bytes := (if Verified = 2 then Black else Green);
            begin
               for I in 0 .. 1 loop
                  Images.Append (Image_Quad'(Fill, 32, 16, (16 + 64 * I, 160 + Shift, 64, 32),
                                             (24, 164 + Shift, 112, 24)));
               end loop;
            end;
         end if;
         return GPU.Build_Submission
           (Background, Triangle_Command_Vectors.Empty_Vector, Icon_Command_Vectors.Empty_Vector,
            Rectangle_Command_Vectors.Empty_Vector, (Width => X, Height => Y, Main_Width => X, Main_Height => Y,
                                                    others => <>),
            Theme_Dark, Guikit.Text.Build_Glyphs (Font, Labels, Text_Command_Vectors.Empty_Vector), Images);
      end Frame;

      function Frame_Matches return Boolean is
         use type Interfaces.Unsigned_32;
         --  Green and black have identical byte order for RGBA and BGRA.
         Expected : constant Interfaces.Unsigned_32 := (if Verified = 2 then 16#000000FF# else 16#00FF00FF#);
         Top : constant Natural := (if Verified = 1 then 168 else 164);
         Background : Interfaces.Unsigned_32;
      begin
         GPU.Settle_Readback (Device);
         Background := GPU.Readback_Pixel (Device, 150, 170);
         if Background = 0 or else Background = Expected
           or else not GPU.Readback_Region_Has_Ink (Device, 20, 80, 120, 24)
         then
            return False;
         end if;
         for Y in 160 .. 195 loop
            for X in 16 .. 143 loop
               declare
                  Inside : constant Boolean := Verified /= 3 and then X in 24 .. 135 and then Y in Top .. Top + 23;
               begin
                  if GPU.Readback_Pixel (Device, X, Y) /= (if Inside then Expected else Background) then
                     return False;
                  end if;
               end;
            end loop;
         end loop;
         return True;
      end Frame_Matches;

      procedure Cleanup is
      begin
         if Started then
            Started := False;
            GPU.Shutdown (Device);
            if not Headless and then W.Initialized (Native) then
               W.Destroy (Native);
            end if;
            if not Headless then
               Glfw.Shutdown;
            end if;
         end if;
      end Cleanup;
      function Present (X, Y : Glfw.Size) return Boolean is
      begin
         Width := X;
         Height := Y;
         if Headless then
            if Verified in 0 | 4 then
               if GPU.Initialize_Headless (Device, 960, 720) /= GPU.Vulkan_Swapchain_Ready then
                  return False;
               end if;
               GPU.Set_Readback_Enabled (Device, True);
            end if;
         else
            GPU.Ensure_Ready (Device, Native, Positive (X), Positive (Y));
         end if;
         declare
            Result : constant GPU.Vulkan_Status :=
              GPU.Present_Frame (Device, Frame (Positive (X), Positive (Y)), Positive (X), Positive (Y));
         begin
            Win.Dirty := Result = GPU.Vulkan_Present_Skipped;
            Presented := Result = GPU.Vulkan_Presented;
            if not Win.Dirty and then not Presented then
               return False;
            end if;
            if Smoke and then Presented then
               if not Frame_Matches then
                  return False;
               end if;
               Verified := Verified + 1;
               if Verified = 5 then
                  return False;
               end if;
               if Verified = 4 then
                  GPU.Shutdown (Device);
                  GPU.Set_Readback_Enabled (Device, True);
               end if;
               Win.Dirty := True;
            end if;
         end;
         return True;
      end Present;
      procedure Present_Loop is
      begin
         while Headless or else not W.Should_Close (Native) loop
            exit when Smoke and then Clock >= Deadline;
            declare
               X, Y : Glfw.Size;
            begin
               if Headless then
                  X := 960;
                  Y := 720;
               else
                  W.Get_Framebuffer_Size (Native, X, Y);
               end if;
               if X > 0 and then Y > 0 and then (Win.Dirty or else X /= Width or else Y /= Height) then
                  exit when not Present (X, Y);
               end if;
            end;
            if not Headless then
               GPU.Wait_For_Events (0.05);
            end if;
         end loop;
      end Present_Loop;

   begin
      --  The system's fallback faces draw what the interface's face lacks, such as Urdu's heh goal and yeh barree.
      if Guikit.Text.Initialize (Font, Primary, Guikit.Fonts.Fallback_Font_Paths (Primary)) /= Text_Render_Success
      then
         return False;
      elsif Headless and then not Smoke then
         return Frame (960, 720).Glyph_Vertex_Count > 0;
      end if;
      if not Headless then
         Glfw.Init;
         Started := True;
         GPU.Configure_Window_Hints (Resizable => True, Visible => True);
         W.Init (Native, 960, 720, Title);
         W.Enable_Callback (Native, W.Callbacks.Refresh);
         W.Enable_Callback (Native, W.Callbacks.Key);
         W.Show (Native);
      else
         Started := True;
      end if;
      GPU.Set_Readback_Enabled (Device, Smoke);
      Present_Loop;
      Cleanup;
      return Presented and then (not Smoke or else Verified = 5);
   exception
      when Glfw.Initialization_Exception | Glfw.Operation_Exception =>
         Cleanup;
         return False;
      when others =>  --  AQ: audited exception boundary. Release native and GPU resources before propagating.
         Cleanup;
         raise;
   end Show;
end Viewer_Window;
