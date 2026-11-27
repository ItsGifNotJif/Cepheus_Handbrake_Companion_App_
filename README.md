This is a companion app for HandBrake: Open Source Video Transcoder.
==============================================================================

The purpose of this app is to have easy, intuitive and fast way to set up video files for transcoding via Handbrake into several video formats, unaltered or altered.

It's not meant for low amount of files, rather, it's main goal is to streamline processing of hundreds or thousands of video files by keeping only the footage you want, and batch encoding just those parts with Handbrake.
For example, current use of the tool is trascoding old footage from weddings from the original unedited 4k .mp4 into more storage friendly edited 1080p .mkv files. Original files are large and probably won't be used anymore, but its hard to delete so many years of work, and "just in case" some footage needs to be kept.
Instead of transcoding entire files, with this tool one or several scenes can be selected from file to be preserved, while everything else is lost. 

This tool can be used on one system to do everything, or it can be on one system to review the files (for example, main system with large display), and on other system to process them (for example a file storage/rendering server).


**Clankers were used to write _SOME_ of this app.**


Requirements
==
This app uses Handbrake CLI, not the GUI (Although GUI is needed once during setup). Specific CLI version is [HandBrakeCLI-1.10.1](https://github.com/HandBrake/HandBrake/releases/download/1.10.1/HandBrakeCLI-1.10.1-win-x86_64.zip). (Zip file for this version is included in this repository).

For this app to function a video player is necessary. Player of choice is [PotPlayer](https://potplayer.tv/) (personal preference, it has a nice GUI and several features that made it player of choice for this project). For other media players to work (like VLC) the app code needs to be re-written (one of the big clankers could do it easily if so inclined).

This app is meant for Windows 10. Other windows version **_may_** work, but all my systems use Linux/Windows 10, so other versions of Windows have not (and will not) be tested. 




This app has two halves that in one script:

**VideoScene Review** - Runs on the viewing PC. You watch each video in PotPlayer and mark
           the start and end of every scene worth keeping. Nothing is encoded
           here. The result is a small "export" file (.json).

**VideoRenderQueue** - Runs on the file server. It reads the export file, checks it, and
           encodes each kept scene with HandBrakeCLI, one at a time, using the
           server's own file paths. The viewing PC can be switched off while
           this runs.

Original videos are only ever READ. The app never modifies or deletes them.
-----

 FILES AND HOW TO LAUNCH THEM

 **VideoSceneReview.ps1**   -   The one and only program (both halves).
  
  **Run-VideoSceneReview.cmd**  -  Starts the REVIEW window. Use on the viewing PC to review footage and to pre-process media.
  
**Run-VideoRenderQueue.cmd** -   Starts the script with the -RenderOnly switch,
                              which opens straight into the RENDER QUEUE
                              window. Use on the file server.

Keep the .ps1 and its .cmd file in the same folder. Double-click the .cmd.
The review window also has a "Render queue..." button, so the render half can
be used from the viewing PC too if you ever want to.

Requirements: Windows 10 with Windows PowerShell 5.1 (built in). The review
half needs PotPlayer. The render half needs HandBrakeCLI and your preset.
