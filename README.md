This is Cepheus, a companion app for HandBrake: Open Source Video Transcoder.
==============================================================================
_!!!Caution!!! This documentation explains every single element of the workflow and UI in excruciating PhD-level nerdism!!! Read at your own discretion!!!_
===

_And yes I know there are probably other tools that do similar thing better, but I wasn't able to find anything suited specifically for my needs, so this is what I came up with._
## Contents

1. [What the app is for](#what-the-app-is-for)
2. [Requirements](#requirements)
3. [Files and how to launch them](#files-and-how-to-launch-them)
4. [Typical workflow, start to finish](#typical-workflow-start-to-finish)
5. [REVIEW WINDOW (viewing PC): every button, field and list](#review-window-viewing-pc-every-button-field-and-list)
6. [Selection rules (A / B / C / D)](#selection-rules-a--b--c--d)
7. [Settings window](#settings-window)
8. [Export dialog and the export file](#export-dialog-and-the-export-file)
9. [RENDER QUEUE WINDOW (file server): every button and field](#render-queue-window-file-server-every-button-and-field)
10. [How a scene becomes a HandBrake command](#how-a-scene-becomes-a-handbrake-command)
11. [Output naming and containers](#output-naming-and-containers)
12. [Files the app creates and where they live](#files-the-app-creates-and-where-they-live)
13. [Options you can change in the code](#options-you-can-change-in-the-code)
14. [Safety guarantees](#safety-guarantees)
15. [Troubleshooting and known limits](#troubleshooting-and-known-limits)

## 1. What the app is for

The purpose of this app is to have easy, intuitive and fast way to set up video files for transcoding via Handbrake into several video formats, unaltered or altered.

It's not meant for low amount of files, rather, it's main goal is to streamline processing of hundreds or thousands of video files by keeping only the footage you want, and batch encoding **_only_** those parts with Handbrake.
For example, current use of the tool is trascoding old footage from weddings from the original unedited 4k .mp4 into more storage friendly edited 1080p .mkv files. Original files are large and probably won't be used anymore, but its hard to delete so many years of work, and "just in case" some footage needs to be kept. Of course, this tool can be used for all kinds of videos.
Instead of transcoding files in their entirety, with this tool one or several scenes can be selected from file to be preserved, while everything else is cut. It's sort of half-way between Handbrake and a dedicated video editing software like Premiere.

This tool can be used on a single system to do everything, or it can be on one system to review the files (for example, main system with large display), and on other system to process them (for example a file storage/rendering server).


**Clankers were used to write _SOME_ of this app.**


## 2. Requirements

This app uses Handbrake CLI, not the GUI (Although GUI is needed once during setup). Specific CLI version is [HandBrakeCLI-1.10.1](https://github.com/HandBrake/HandBrake/releases/download/1.10.1/HandBrakeCLI-1.10.1-win-x86_64.zip). (Zip file for this version is included in this repository).

For this app to function a video player is necessary. Current player of choice is [PotPlayer](https://potplayer.tv/) (personal preference, it has a nice GUI and several features that made it player of choice for this project). For other media players to work (like VLC) the app code needs to be re-written (one of the big clankers could do it easily if so inclined).

This app is meant for Windows 10. Other windows version **_may_** work, but all my systems use Linux/Windows 10, so other versions of Windows have not (and will not) be tested. 


## 3. Files and how to launch them

This app has two elements and one script:

- **VideoSceneReview** — Launcher for scene reviewer. Intended to be used on the viewing PC. You watch each video in PotPlayer and mark the start and end of every scene worth keeping. Nothing is encoded here. The result is a small "export" file (.json).
- **VideoRenderQueue** — Launcher for renderer. Intended to be used on the file server/render machine. It reads the export file, checks it, and encodes each kept scene with HandBrakeCLI, one at a time, using the server's own file paths. The viewing PC can be switched off while this runs. 
- **VideoSceneReview.ps1** — The program itself.

Original videos are only ever READ. The app never modifies or deletes them.
-----

Keep the .ps1 and its .cmd file in the same folder. Double-click the .cmd.
The review window also has a "Render queue..." button, so the render half can
be used from the viewing PC too if you ever want to.

Requirements: Windows 10 with Windows PowerShell 5.1 (built in). The review
half needs PotPlayer. The render half needs HandBrakeCLI and your preset.

## 4. Typical workflow

To view and pre-process the files

1. Start "Run-VideoSceneReview.cmd"
2. Click "Select source folder..." (or drag a folder onto the window). Local folders, network (UNC) paths and mapped drives all work. **By default subfolders are not scanned for files, only top-level folder. There is a toggle for this behavior (2.1)**
3. When all files are loaded, "PotPlayer not Connected" status message disappears, and file name, location, current playtime, total playtime and "PotPlayer connected" message appear instead, playlist on the right of the window gets populated will all files in the folder and PotPlayer media player automatically launches.
   
<img width="1154" height="530" alt="image" src="https://github.com/user-attachments/assets/35facc4a-d7f7-4489-a59d-b2c2502e5e0d" />



5. Watch files in PotPlayer. For every scene to keep: press A at the start at suitable time, B at the end whenever you want the scene to end, then C to confirm the scene. Repeat as needed.
6. Press D when the video is finished. The next video in playlist automatically opens.
7. When done (or whenever you want a snapshot) click "Export for server...". Choose where to save the .json file, the preset name and the format.
   
   <img width="581" height="225" alt="image" src="https://github.com/user-attachments/assets/0728467e-e6c7-4171-8178-c55401b5a70f" />



To process the files (on a separate rendering machine/file server, or on the same machine)

7. Start "Run-VideoRenderQueue.cmd" or click on "Render queue..." in previous app window. 
8. Choose the export file, the server's local source folder and an output folder. Click "1. Validate / build queue". The "VideoScene Review" window can now be safely closed.
9. Click "2. START queue".
        <img width="1059" height="327" alt="image" src="https://github.com/user-attachments/assets/763ca83d-aa5e-4435-b706-8a0ccfeba021" />

11. Inspect the finished files yourself before deleting any originals.
12. Back on the viewing PC press "Refresh (F5)" so the playlist only shows what is left. If you scan the same folder again with some files deleted already, those files will disappear from playlist to avoid errors.
    


## 5. Review window

The entire window looks like this:
<img width="1041" height="716" alt="image" src="https://github.com/user-attachments/assets/cbefc505-d439-4d8e-be74-3410e4b0c46c" />



### Top Bar

<img width="1044" height="77" alt="image" src="https://github.com/user-attachments/assets/3fe5423a-54d6-440f-835b-5b2003247f2f" />

- **Select source folder...** — Pick the folder with the videos to review. Supported types: mp4, mkv, avi, mov, wmv, m4v, mpg, mpeg, ts, m2ts, webm, flv, vob, 3gp. Opening a folder resumes at the first video that is not yet marked complete.
- **Refresh (F5)** — Rescans the same folder and rebuilds the playlist from the files that are still there. Deleted files drop out, new files appear. If the open video is still present it stays open; if it was deleted the app moves to the first unfinished video. Review records for deleted files stay in the project file (they just stop being listed or exported). If a deleted file had unconfirmed scenes you get a warning. F5 on the keyboard does the same.
- **Include Subfolders** - An option to toggle whether subfolders are scanned for items (the setting is remembered). Files are then listed with their relative path, e.g. Season1\ep01.mp4. Ticking or unticking rescans the open folder at once; reviewed work is kept in the project file even for files that drop out of the list. The Recycle Bin and System Volume Information folders are skipped, unreadable subfolders are ignored. Notes: the render queue's "Server source folder" must be the matching top folder, since each job keeps its relative path. Files with the same name in different subfolders get output names ending _2, _3 so nothing is overwritten.
- **(folder path label)** — Shows the current source folder. You can also drop a folder anywhere on the window; it behaves exactly like the button.
- **Render queue...** — Opens the Render Queue window (section 8).
- **Export for server...** — Opens the export dialog (section 7).
- **Settings...** — Opens the Settings window (section 6).

### Current Video Area
<img width="1035" height="104" alt="image" src="https://github.com/user-attachments/assets/0a2a5544-3266-44cf-87c2-9e24c03d1cbe" />

- **Large file name** — The video being reviewed.
- **Grey path line** — Its full path.
- **Player status line** — Live playback time and total length, read from PotPlayer about 2.5 times a second. Shows "PotPlayer connected" when everything matches. It turns red with "(!) PotPlayer seems to show a different file" if PotPlayer's window title does not contain the current file name (for example if you changed videos inside PotPlayer by hand). It is a warning only; capture still works.
- **Pending A / Pending B** — The start and end times you have captured but not yet confirmed with C.

THE FOUR ACTION BUTTONS (each also shows its hotkey)
<img width="1034" height="74" alt="image" src="https://github.com/user-attachments/assets/78a4aeec-2bcd-4c9c-b444-88ea5569bcb2" />

- **A - SET START** — Stores the current PotPlayer time as the start.
- **B - SET END** — Stores the current time as the end.
- **C - END SCENE** — Confirms the pending A/B pair as one kept scene. Does not change video.
- **D - FILE COMPLETE + NEXT** — Confirms everything for this video and opens the next one. See section 5 for the rules.

ACTION STATUS LINE (blue)

<img width="188" height="27" alt="image" src="https://github.com/user-attachments/assets/775fd2f7-1f27-43ee-8dcc-fd35fae37891" />

Shows the last thing that happened with a time stamp, for example
"C scene added: 01:50.196 - 11:25.756". Useful when you use hotkeys and the
window is not in front.

SCENES LIST (left, large)

<img width="692" height="363" alt="image" src="https://github.com/user-attachments/assets/0a43f508-e281-4bbb-9408-e879552626c8" />

Shows ALL scenes in the whole project, not just the current video.
Columns: File, #, Start, End, Length, Status.
- **Status "editing"** — scenes of the video you are working on (rows are highlighted pale yellow). Marked for files that have had scenes selected but the file as a whole has not yet been completed.
- **Status "confirmed"** — scenes of videos you finished with D
- **Status "draft"** — scenes of videos you started but did not finish
  
  <img width="668" height="65" alt="image" src="https://github.com/user-attachments/assets/c44406a3-0c97-4f3a-b028-e28f84e2b72f" />

Double-click a row to open that video in PotPlayer at the scene's start.
Select a row and press the Delete key (or the delete button) to remove it.

FILES LIST (right)

<img width="348" height="347" alt="image" src="https://github.com/user-attachments/assets/e4c04530-ea83-4db8-acfd-0ccbad5dff40" />

- **The playlist. Each row: [done] or [** — ] then the file name and, in brackets,
the number of scenes. Double-click a row to open that video. Videos open from
the beginning (0:00), not from PotPlayer's remembered position.

### Bottom Buttons And Options
<img width="1021" height="38" alt="image" src="https://github.com/user-attachments/assets/335a5cd2-3e8d-4855-be19-76b8b7847f14" />

- **Delete selected scene** — Removes the highlighted scene (asks first). If the video was already completed, press D again to confirm the corrected version.
- **Previous video** — Opens the previous file in the playlist.
Next video (no completion) Opens the next file WITHOUT marking this one done.
- **Reopen in PotPlayer** — Loads the current video into PotPlayer again.
- **[ ] Global hotkeys on** — Turns the global hotkeys on or off.
- **[ ] Keep this window on top** — Keeps the review window above other windows.

### Bottom Lines
<img width="1033" height="45" alt="image" src="https://github.com/user-attachments/assets/92b3b688-2f55-4d8d-8698-ee00873bda2c" />

- **Progress line** — "Reviewed X of Y files | N confirmed scenes | time retained".
- **Save line** — When the project was last saved and where.

## 6. Selection rules (a / b / c / d)

- **A and B both set** — Only the footage that's between starting point A and ending point B is transcoded, everything else is lost.
- **A only** — Keep from A to the natural end of the video.
- **B only** — Keep from the beginning (0:00) to B.
- **Neither set** — The scene is rejected (a message explains).
Start must be earlier than end, otherwise the scene is refused.
You can add as many scenes per video as you like (repeat A, B, C).
E ends current scene selection, but doesn't end processing of the video. So if you want to split one long file into numerous shorter files, mark points A and B, and after every start/ending point click E to finalize the scene, then select another scene.

D confirms the whole video. If you press D with unconfirmed A/B times it
asks whether to discard them. If you press D with no scenes it asks whether
to mark the video "reviewed, nothing to keep".
Completed videos can be reopened and corrected; pressing D again replaces the
earlier selection with the latest one.
Drafts and pending A/B times are saved automatically after every action, so
closing the program (or a crash) does not lose work.

DEFAULT HOTKEYS (global; work while PotPlayer is in front)

- **Ctrl+Q = A (start)** - marks starting point A (video will be transcoded from this point)
- **Ctrl+W = B (end)** - marks ending point B (video will be transcoded up to this point)
- **Ctrl+E = C (end scene)** - finalizes A/B point selection for current scene, allows another scene to be selected
**Ctrl+R = D (file complete + next)** - marks video as "done" as in "all scenes are selected" and autoplays next video in the playlist.
  
A short system sound plays when a hotkey action succeeds. By default the hotkeys are only active while PotPlayer or the review window has focus, so Ctrl+W, Ctrl+R and so on keep working normally in other programs.

_Q+W+E+R keys have been selected for ergonomics, as it's pretty easy to click those buttons with left hand while holding CTRL and using the right hand to scroll through the video in PotPlayer_

**_ALL HOTKEYS CAN BE RE-DEFINED IN THE SETTINGS MENU FOR CUSTOM CONTROL OPTIONS_**

## 7. Settings window (button "settings..." in the review window)

<img width="578" height="365" alt="image" src="https://github.com/user-attachments/assets/a096bd6a-695a-47b0-8e78-24fa9a3ab159" />

Four shortcut boxes (A, B, C, D) Click a box and press the key combination you want. A modifier (Ctrl, Alt or Shift) is required unless you use an F-key. Two actions cannot share a shortcut. The program test-registers each shortcut and tells you if Windows or another program already owns it (for example AMD Radeon Software uses some Ctrl+Shift combinations), including the Windows error number.

Reset to defaults Restores Ctrl+Q / W / E / R.

PotPlayer Path to PotPlayerMini64.exe, with a "Browse" button.

Default output format MKV, MP4, MOV or WebM. Used as the starting choice in the export dialog and the render window. MKV is the default. This choice is carried over to RenderWindow, so if different format is selected here (for example MP4) that format will be pre-selected in RenederQueue window (this can however be changed later in RenderQueue, the choice is not locked).

Hotkeys are only active while PotPlayer or this window is focused On by default. Turn it off to make the
hotkeys work system-wide.

Save / Cancel

Settings are saved in  %APPDATA%\VideoSceneReview\settings.json

**_For more ergonomic button mapping custom control surfaces may work. Tourbox Elite Controller has been tested with custom button definitions via Tourbox Software, but other control surfaces (like [macropads](https://ae-pic-a1.aliexpress-media.com/kf/S9ed8ead26ae84c12aaee3c95ba5c21f0D.jpg)) have not been tested, though purely theoretically they should work_**
