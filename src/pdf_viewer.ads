with Viewer_Chooser;
--  Desktop entry points and localized command dispatch.
package Pdf_Viewer is
   --  Supported application invocations.
   --  @enum Desktop Open the reader window.
   --  @enum Help Print supported options.
   --  @enum Version Print the Alire version of this application.
   --  @enum Smoke Exercise the two shipped locales.
   --  @enum Headless Build the desktop frame without presentation.
   --  @enum Live Verify presentation and framebuffer readback.
   --  @enum Check Open a document with structural repair disabled.
   --  @enum Check_Repair Open with structural repair enabled.
   --  @enum Invalid Reject input outside this command set.
   type Command is (Desktop, Help, Version, Smoke, Headless, Live, Check, Check_Repair, Invalid);

   --  Decode one optional switch. Reject unexpected operands.
   --  @param Argument One command-line token.
   --  @return The matching switch or Invalid.
   function Parse (Argument : String) return Command;

   --  Execute a command and return the process status.
   --  @param Action Selected invocation.
   --  @param Files Initial desktop tabs or smoke test inputs.
   --  @param Path User-selected input for structural checks.
   --  @param Forward SyncTeX target LINE:FILE to show in the first desktop file.
   --  @return Zero for success, 77 for unavailable live smoke, one for failure.
   function Run
     (Action : Command; Path : String := ""; Files : Viewer_Chooser.Paths.Vector := Viewer_Chooser.Paths.Empty_Vector;
      Forward : String := "")
      return Natural;
end Pdf_Viewer;
