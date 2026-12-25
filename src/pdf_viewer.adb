with Ada.Strings.Unbounded;
with Viewer_Desktop;
with Pdflib;
with Pdflib.Diagnostics;
with Viewer_Sessions;
with Ada.Environment_Variables;
with Ada.Strings.Fixed;
with Glfw;
with Ada.Text_IO;
with Hostkit.Host;
with Hostkit.Resources;
with Messages.Arguments;
with Messages.Program_Locale;
with Messages.Result;
with Messages.Runtime;
with Pdf_Viewer_Config;
with Viewer_Window;

package body Pdf_Viewer is
   function Parse (Argument : String) return Command is
     (if Argument = "--help" then Help
      elsif Argument = "--version" then Version
      elsif Argument = "--headless-smoke" then Smoke
      elsif Argument = "--headless-gui" then Headless
      elsif Argument = "--live-smoke" then Live
      elsif Argument = "--check" then Check
      elsif Argument = "--check-repair" then Check_Repair
      else Invalid);

   type Label is (Title, Welcome, Quit, Usage, Failed, Unavailable);
   function Name (Key : Label) return String is
     (case Key is
         when Title => "title", when Welcome => "welcome", when Quit => "quit",
         when Usage => "help", when Failed => "failed", when Unavailable => "unavailable");

   function Can_Present return Boolean is
      use type Hostkit.Host.Kind;
      Backend : constant String := Glfw.Version_String;
   begin
      if Hostkit.Host.Current = Hostkit.Host.Linux and then Ada.Strings.Fixed.Index (Backend, "X11") /= 0
        and then Ada.Strings.Fixed.Index (Backend, "Wayland") = 0
      then
         return Ada.Environment_Variables.Value ("DISPLAY", "") /= "";
      end if;
      return Hostkit.Host.Has_Window_Server;
   end Can_Present;

   function Run
     (Action : Command; Path : String := ""; Files : Viewer_Chooser.Paths.Vector := Viewer_Chooser.Paths.Empty_Vector;
      Forward : String := "")
      return Natural is
      Catalog : Messages.Runtime.Instance;
      Locale : constant String := Messages.Program_Locale.Detected (Hostkit.Host.Native_Locale);
      function Text (Key : String; Language : String := Locale) return String is
         use type Messages.Result.Render_Status;
         Args : Messages.Arguments.Arguments;
         Value : constant Messages.Result.Render_Result :=
           Messages.Runtime.Render (Catalog, Language, Key, Args);
      begin
         if Value.Status /= Messages.Result.Success then
            raise Program_Error with Key;
         end if;
         return Messages.Result.Output_Text (Value.Text);
      end Text;

      Active_Locale : Ada.Strings.Unbounded.Unbounded_String := Ada.Strings.Unbounded.To_Unbounded_String (Locale);
      procedure Change (Code : String) is
      begin
         Active_Locale := Ada.Strings.Unbounded.To_Unbounded_String (if Code = "" then Locale else Code);
      end Change;
      function Local (Key : String) return String is (Text (Key, Ada.Strings.Unbounded.To_String (Active_Locale)));

      function Validate return Natural is
         use Viewer_Sessions;
         use type Pdflib.Status;
         App : Controller;
         Id : Session_Id;
         Result : Pdflib.Status;
         Info : Snapshot;
         function Failure return String is
           (if Info.Changed then "changed"
            elsif Info.Bad_Encryption then "malformed"
            else (case Result is
                     when Pdflib.Password_Required => "locked",
                     when Pdflib.Encrypted_Document => "unknown_handler",
                     when Pdflib.IO_Error | Pdflib.Invalid_Argument => "io_failure",
                     when Pdflib.Resource_Limit_Exceeded => "limit",
                     when Pdflib.Invalid_Document => "invalid_pdf",
                     when Pdflib.Unsupported_Feature | Pdflib.Unsupported_Version => "unsupported",
                     when Pdflib.Cancelled => "cancelled",
                     when others => "internal"));
         procedure Open_Source is
         begin
            Start (App, Hostkit.Resources.Beside_Executable ("share/fonts/urw-base35"), Result);
            if Result = Pdflib.Success then
               Open (App, Path, Id, Result, Repair => Action = Check_Repair);
            end if;
            if Result = Pdflib.Success then
               while Pending (App) > 0 loop
                  Poll (App);
                  if Pending (App) > 0 then
                     delay 0.002;
                  end if;
               end loop;
               Info := Inspect (App, Id);
               Result := Info.Result;
            end if;
         end Open_Source;

      begin
         Open_Source;
         Shutdown (App);
         if Result /= Pdflib.Success then
            Ada.Text_IO.Put_Line (Text (Failure));
            return 1;
         end if;
         Ada.Text_IO.Put_Line
           (Text (if Info.Repaired then "recovered" elsif Action = Check then "strict_ok" else "ordinary_ok")
            & Info.Pages'Image);
         if Info.Inconsistent then
            Ada.Text_IO.Put_Line (Text ("restricted"));
         end if;
         for Code in Viewer_Sessions.Repair_Flags'Range loop
            if Info.Repairs (Code) then
               Ada.Text_IO.Put_Line
                 (Text (case Code is
                           when Pdflib.Diagnostics.Xref_Reconstructed => "repair_xref",
                           when Pdflib.Diagnostics.Header_Offset_Applied => "repair_header",
                           when Pdflib.Diagnostics.Stream_Length_Repaired => "repair_stream",
                           when Pdflib.Diagnostics.Page_Tree_Rebuilt => "repair_tree"));
            end if;
         end loop;
         Ada.Text_IO.Put_Line (Text ("scope"));
         return 0;
      end Validate;
      function Present return Natural is
      begin
         if Action /= Headless and then not Can_Present then
            Ada.Text_IO.Put_Line (Text ("unavailable"));
            return (if Action = Live then 77 else 1);
         end if;
         if not (if Action = Live and then Files.Is_Empty
                 then Viewer_Window.Show (Text ("title"), Text ("welcome"), Text ("quit"), False, True)
                 else Viewer_Desktop.Show (Files, Local'Access, Action = Headless, Action = Live,
                                           Set_Locale => Change'Access, Source_Target => Forward))
         then
            Ada.Text_IO.Put_Line (Text ("failed"));
            return 1;
         end if;
         return 0;
      end Present;
   begin
      Messages.Runtime.Initialize (Catalog, Hostkit.Resources.Beside_Executable ("share/catalogs/pdf_viewer.catalog"));
      case Action is
         when Help | Invalid =>
            Ada.Text_IO.Put_Line (Text ("help"));
            return (if Action = Help then 0 else 1);
         when Version =>
            Ada.Text_IO.Put_Line (Text ("title") & " " & Pdf_Viewer_Config.Crate_Version);
         when Smoke =>
            for Key in Label loop
               if Text (Name (Key), "en") = "" or else Text (Name (Key), "de") = ""
                 or else Text (Name (Key), "da") = ""
               then
                  return 1;
               end if;
            end loop;
         when Check | Check_Repair => return Validate;
         when Desktop | Live | Headless =>
            return Present;
      end case;
      return 0;
   end Run;
end Pdf_Viewer;
