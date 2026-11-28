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
5. [Short tutorial video on app usage and workflow](#Short tutorial video on app usage and workflow)
6. [REVIEW WINDOW (viewing PC): every button, field and list](#review-window-viewing-pc-every-button-field-and-list)
7. [Selection rules (A / B / C / D)](#selection-rules-a--b--c--d)
8. [Settings window](#settings-window)
9. [Export dialog and the export file](#export-dialog-and-the-export-file)
10. [RENDER QUEUE WINDOW (file server): every button and field](#render-queue-window-file-server-every-button-and-field)
11. [How a scene becomes a HandBrake command](#how-a-scene-becomes-a-handbrake-command)
12. [Output naming and containers](#output-naming-and-containers)
13. [Files the app creates and where they live](#files-the-app-creates-and-where-they-live)
14. [Options you can change in the code](#options-you-can-change-in-the-code)
15. [Safety guarantees](#safety-guarantees)
16. [Troubleshooting and known limits](#troubleshooting-and-known-limits)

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
    
## 5. Short tutorial video on app usage and workflow

<iframe width="560" height="315" src="[https://www.youtube.com/embed/video-id](https://www.youtube.com/watch?v=ZCIFIAOBhC4)" frameborder="0" allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture" allowfullscreen></iframe>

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

----

## 7. EXPORT DIALOG AND THE EXPORT FILE

Button "Export for server..." first checks every completed video: the source
must still exist, every scene must have a start before its end, and so on.
Videos not completed are left out (you are told how many). Overlapping scenes
and scenes ending after the known video length produce warnings.
Dialog fields
- **Export file (.json)** — Where to save the export. Browse button available. You are asked before an existing file is replaced.
- **HandBrake preset name** — Stored in the export. It must match a preset the server's HandBrakeCLI can find.
- **Output format** — MKV / MP4 / MOV / WebM. Output names in the export get this extension.
- **Export / Cancel**
  
The export file contains, per completed video: relative path, file name, size,
modified time, duration, status, and every scene (number, start and end in
milliseconds and as text, proposed output name). It also stores the preset
name, container and naming rule. Paths are RELATIVE to the source folder, so
the file works on the server even though the server's folder path is different. This is for cases where viewing PC and rendering PC are two separate machines.
IMPORTANT: The export file is a snapshot made for the server. It is NOT the
`same as VideoReviewProject.json`, which is the app's own working file
(unfinished drafts, pending times, unreviewed videos). Always import the
export file into the render window. Export file has title format similar to this: `VideoReviewExport_20261128_2317.json`

## 8. RENDER QUEUE WINDOW

**FIELDS (top to bottom)**

<img width="1048" height="237" alt="image" src="https://github.com/user-attachments/assets/9716fdb9-2aeb-4bf5-b4a2-46f5cc0b36e8" />

- **Export file (.json)** — The export to import. Browse, press Enter in the box,` or drag the .json` onto the window.
- **Server source folder** — The folder that holds the videos ON THE SERVER. Pre-filled if the review PC's path also exists on this machine. Browse or drop a folder on the box.
- **Output folder** — Where finished files are written. Never the source folder unless you confirm it. Created if missing. Finished files go directly in it (no subfolders).
- **`HandBrakeCLI.exe`** — Path to HandBrakeCLI. Default: C:\Tools\HandBrakeCLI-1.10.1-win-x86_64\` HandBrakeCLI.exe`
- **Preset file (optional)** —` A preset.json` exported from the HandBrake GUI (Presets > Export). If empty the program first looks for the preset built in to the CLI, then in the GUI's saved presets. Fill it in if validation says the preset is not available.
- **Advanced: extra options** — Raw HandBrakeCLI options added AFTER everything else, so they override it. Pre-filled with `--previews` 2:0 which makes HandBrake decode only 2 preview frames while scanning the source (previews are not used by this app). This made scanning/start-up several times faster in testing. Older settings files get it added once automatically; delete it if you ever want the normal scan. Other example (test software encoding): -e x264 -q 22 `--encoder-preset` medium. Not related to naming.
- **Output format** — MKV / MP4 / MOV / WebM. Follows the export file, can be overridden per run. Changing it renames the outputs and requires validating again. (WebM cannot hold H.264/AAC; you get a warning.)
- **Video encoder** — Overrides the encoder in the preset: AMD VCE, NVIDIA NVENC or Intel QSV (H.264 or H.265), software x264, Auto-detect (tries NVENC, then QSV, then VCE), or "Preset's own encoder" for no override. Needs a matching GPU and current drivers. **When you press Validate, a 2-second test encode proves the choice works; if it fails the reason is shown and the queue is not started.** Default: AMD VCE - H.264.
- **Quality (RF/CQ)** — Optional number sent as -q. Works the same as it does in Handbrake GUI. Controls Rate Factor for compression under Constant Quality. Lower numbers mean higher quality and larger file sizes. Ranges from 0 (highest quality/largest file) to 51 (lowest quality/smallest file)
- **Parallel jobs** — 1 (default), 2, 3 or 4 HandBrake jobs at the same time. Important when using Hardware Encoder. While one job is scanning/seeking GPU is not utilized, this setting means while one job is seeking, other is encoding, so total time to process one batch of videos drops. All jobs share the same GPU, CPU and disk, so more is not always faster: try 2 first. Hardware encoders may limit simultaneous sessions (older NVIDIA drivers allow 3). With software x264 each job already uses many cores, so gains are small. Can be changed while the queue runs; it applies to the next job that starts. The CMD window then shows one combined status line (J3 43% | J4 Scanning... ).
- **[ ] Low CPU priority** — Runs HandBrake at "Below Normal" priority so the server stays responsive and doesn't chug. On by default.
- **Text before name** — Text placed in front of the default output name.
- **Text after name** — Text placed after the default name, just before the extension. Letters, digits and symbols are accepted. Windows does not allow  \ / : * ? " < > |  in file names; those are replaced with "_" and validation warns.
- **Example: ...** — Live preview of the first output name.

### Buttons
<img width="1026" height="43" alt="image" src="https://github.com/user-attachments/assets/2839e975-c3f1-4c71-a0bb-39ef26f93755" />

- **Validate / build queue** - Checks everything (below) and prepares the queue.
- **START queue** - Starts processing pending jobs one at a time. Enabled only after a successful validation.
- **Stop after current job(s)** - Lets the running encode(s) finish, then stops.
- **Abort running job(s)** — Stops all running encodes now (asks first). Partial files are discarded and the jobs go back to Pending.
- **Retry failed jobs** — Turns every Failed job back into Pending.
- [ ] Keep PC awake while rendering - Asks Windows not to sleep while the queue runs. OFF by default.

### Validation Checks

<img width="196" height="45" alt="image" src="https://github.com/user-attachments/assets/1ed0e9f8-6bc3-420b-82a3-25de144f0c84" />

- HandBrakeCLI exists and its version is read (shown in the log).
- Output folder exists/can be created and is writable.
- The preset is available to HandBrakeCLI.
- Each source file exists. Size must match the file you reviewed (different size = error, probably replaced). A different modified time is a warning.
- Scene times are valid; scenes ending after the video length are warned.
- Output names do not overwrite anything (see section 10).
- Free space on the output drive. Under 2 GB free is an error. If the worst-case total exceeds free space you get a warning (real output is normally far smaller). Network output folders cannot be checked.
- Very long output paths (over 240 characters) are warned.

### 📋 The Job List

<img width="1060" height="260" alt="image" src="https://github.com/user-attachments/assets/6852d2e1-e563-40d7-ad78-7b841027b929" />

Every scene in the queue is one row in the list.

| Column | Meaning |
|---|---|
| **#** | Job number |
| **Source file** | The original video the scene is cut from |
| **Scene (n / total)** | Which scene of that video this job is |
| **Start** / **End** / **Length** | The scene's time range and duration |
| **Output file** | The name the finished file will get |
| **Status** | `Pending`, `Running`, `Done` or `Failed` |
| **Progress / note** | Current phase, progress, or a short note |

The **summary line** above the list counts jobs by status.

**Row colours**

| Colour | Status |
|:---:|---|
| 🟢 Green | Done |
| 🔴 Red | Failed |
| 🔵 Blue | Running |

#### ⏳ Progress phases

The *Progress / note* column walks through these phases for every job:

| # | You see | What is happening |
|:---:|---|---|
| 1 | `Scanning source...` | HandBrake is reading the source file |
| 2 | `Starting (seeking to the start point)...` | HandBrake is positioning at the scene's start |
| 3 | **Percentage + ETA** | The actual encoding |
| 4 | `Muxing (finalizing)...` | The finished file is being written out |

> [!NOTE]
> The first two phases (scanning and seeking) can take **a minute or more**, so a job sitting at 0% is normal. Reducing previews to 2:0 accelerated this time significantly, other optimizations may also be possible.

---

### 🖥️ CMD Window

The black console window behind the program mirrors the log box, in colour:
<img width="883" height="463" alt="image" src="https://github.com/user-attachments/assets/241d87aa-613e-4349-afa7-e4dd2b4f0eec" />

| Colour | Meaning |
|---|---|
| 🟢 Green | Done / OK |
| 🔴 Red | Error |
| 🟡 Yellow | Warning |
| 🔵 Cyan | Job start |
| ⚪ Grey | Lines written by HandBrake itself, prefixed `hb>` |

While a job is running it also shows:

- **The current phase** (Scanning source, Starting, Encoding, Muxing) with elapsed time, so you can tell the app is alive during the long wait before 0%.
- **Key HandBrake output** (scan, encoder, errors) in grey, prefixed `hb>`.
- **A progress bar** with percentage and ETA, redrawn in place once a second.

The CMD window title also shows the **job number and percentage**.

---

### 📝 Log Box
<img width="1059" height="164" alt="image" src="https://github.com/user-attachments/assets/a7c653a8-12c0-4642-a205-abdcd054f5b8" />

The box at the bottom of the window shows:

- Time-stamped events
- The **exact HandBrakeCLI command** for every job
- Results

On a failure it also shows HandBrake's last error text.

### 🚪 Closing the Window
<img width="346" height="138" alt="image" src="https://github.com/user-attachments/assets/6771cba1-c4d7-4c5f-a8c3-bc2b5d779f7f" />

> [!WARNING]
> Closing is **blocked while a render is running**. Stop or abort the queue first.

In the review app, the render window **hides instead of closing**, so a running queue is never lost.


---

## 10. HOW A SCENE BECOMES A HANDBRAKE COMMAND

For each scene the program runs HandBrakeCLI with these parts:
- **[`--preset-import-file` "<preset file>"]** — only when a preset file is given
- **-Z "<preset name>"** — your preset
- i "<source file on the server>"
- **-o "<output>.partial.<ext>"** — temporary name while encoding
- **-f <container>** — av_mkv, av_mp4, av_mov or av_webm
- **`--start-at` pts:<start*90>** — skipped if the scene starts at 0
- **`--stop-at`** — pts:<(end-start)*90>           skipped if the scene runs to the end
- **-e <encoder> `--encoder-profile` auto** — from the Video encoder drop-down
`--encoder-level` auto `--encoder-preset` <p> (not added for "Preset's own encoder")
- **-q <quality>** — only if Quality is filled in
- **<advanced extra options>** — last, so they override the preset

### Notes

- Times use HandBrake's 90 kHz clock ("pts"): milliseconds x 90.
- HandBrake's `--stop-at` is a DURATION counted from `--start-at`, so the program sends end minus start, not the end time.
- A scene covering the whole video gets no start/stop arguments at all.
- Because the video is re-encoded, cuts are not limited to keyframes.
When HandBrake finishes cleanly the temporary file is renamed to its final name.
If the exit code cannot be read, the program falls back to HandBrake's own
"Encode done!" message. If success cannot be confirmed, the file is KEPT as a
.partial for you to inspect. Only a confirmed real failure removes the partial.

---

## 11. OUTPUT NAMING AND CONTAINERS

Default names: 
- **One scene (or whole video):** — <original name>.<ext> - If video is processed completely unchanged, or if just one scene is selected the original file name remains unchanged
- **Several scenes from a video:** — <original name>_part_1.<ext> <original name>_part_2.<ext> ... - files get automatically renamed with incremental numbers
  
The render queue then adds its "Text before name" / "Text after name". 
Clear or change that box for other naming.
Scene numbers follow time order within the video.
With the text fields:
<text before><default name without extension><text after>.<ext>

## Collisions

An existing file is **_never_** overwritten. If a name is taken the next free name
is used: name.mkv, name_2.mkv, name_3.mkv and so on. The name is re-checked
at the moment the encode finishes.
Containers offered (the ones HandBrakeCLI 1.10 lists): MKV (default), MP4, MOV,
WebM.

## 12. FILES THE APP CREATES AND WHERE

``<source folder>\`VideoReviewProject.json`` - The review working file: confirmed scenes, drafts, pending times. Written after every action. Needed to continue or correct a review.
``<your chosen path>\VideoReviewExport_<date>_<time>.json`` - The export for the server (section 7).
``<export>`.json.queue.json`` - Render job states, so the queue can resume after a restart. Reloading the same export restores Done and Failed jobs.
``<export>`.json.log.txt`` - Running log of the render window.
``<export>.json_logs\`job001.out.txt`,` job001.err.txt` ...`` - HandBrake's own output for each job (progress and messages).
`%APPDATA%\VideoSceneReview\settings.json` - Review settings: hotkeys, PotPlayer path, default format, preset name, last export path.
`%APPDATA%\VideoRenderQueue\settings.json` - Render settings: folders, HandBrakeCLI path, preset file, extra options, low priority, keep awake, name text.
`Deleting a settings.json` - file restores that part's built-in defaults.

## 13. OPTIONS YOU CAN CHANGE IN THE CODE

`Open Cepheus - Main Core.ps1` in Notepad (or any editor). Save it as UTF-8 and keep a copy of the original. Search for the names below.

**Defaults Near The Top Of The Script**

$script:DefaultOutputFormat = "mkv" - Default container. Use "mkv", "mp4", "mov" or "webm". A format saved in `Settings` overrides this.
$script:OutputFormats -The table of containers offered (Key, Label, HandBrake name, file extension). Add or remove rows to change what the drop-downs list.
$script:PotPlayerExe - Default PotPlayer location.
$script:PresetName - Default HandBrake preset name written into exports ("Default File Reducer No Filter"). **Default preset is included in this repo**
$script:Extensions - Video file types the review app scans for.
$script:HotkeysEnabled - Whether global hotkeys start switched on (true).
$script:HotkeysOnlyInPlayer - true = hotkeys only active while PotPlayer / this window has focus; false = system-wide.

### Default Hotkeys

Function Get-DefaultHotkeys. Each line is Action, Mods, Vk.
Mods: Alt = 1, Ctrl = 2, Shift = 4 (add them: Ctrl+Shift = 6).
Vk: the key's virtual-key code (A-Z are 65-90, digits 48-57, F1-F12 112-123).
Current: Ctrl + Q(81), W(87), E(69), R(82).
Hotkeys saved in Settings override these; delete
`%APPDATA%\VideoSceneReview\settings.json` to apply new code defaults.

### Render Window Defaults

- **$script:S = [ordered]@{ ... }** — (search for "HbExe")
HbExe        default HandBrakeCLI path
OutputFolder, ServerRoot, PresetFile, ExtraArgs   start empty
LowPriority  $true     KeepAwake  $false
NamePrefix, NameSuffix   start empty
- **$script:RqPresetName** — Preset name used if the export has none.
Values saved by the window (`render settings.json`) override these.
THRESHOLDS AND BEHAVIOUR (search for the text shown)
- **$timer.Interval = 400** — how often the review window reads PotPlayer (milliseconds)
- **$gateTimer.Interval = 150** — how fast hotkeys switch on/off with focus
- **$rqTimer.Interval = 1000** — how often the render queue checks progress
- **-lt 2GB** — minimum free space (validation and before each job)
- **-gt 240** — output path length that triggers a warning
- **"BelowNormal"** — priority used when Low CPU priority is on
- **[double]$DurationMs - 50** — a scene ending within 50 ms of the video's end is treated as "to the end" (no stop-at)
- **604800000** — largest playback time accepted from PotPlayer (7 days, in milliseconds)
- **-gt 1000** — (in Validate-Queue)  a scene ending more than 1 s after the known video length produces a warning
- **2** — (modified-time check)       seconds of tolerance before a "modified time differs" warning

### Naming Rules

Function `Get-OutputName` builds the default names (base and base_part_N; "_(processed)" is the default of the render queue box). 
Function `Apply-JobFormat` adds the before/after text and the extension. 
`Get-FreeName` produces the _2, _3 collision names.

### Player Interface (advanced)
`Get-PlayerValue` reads PotPlayer with window messages 0x5004 (position) and 0x5002 (duration). Open-InPlayer starts videos with /current and /seek=.
These are the only places that depend on PotPlayer, which is where support for another player could be added.

### App Name And Window Titles

Near the top of Cepheus - Main Core.ps1:
`$script:AppName` - main window title, message boxes, review console title
`$script:AppVersion` - text after the name in the main title ("" = none)
`$script:RenderName` -  render window title, its message boxes, its console title
The settings folder (`%APPDATA%\VideoSceneReview`) and the export file format
name are internal and are deliberately not renamed.

### Launch Banner (console window)
`Near the top of Cepheus - Main Core.ps1`, right after the param line:
$script:ShowBanner   $true = print the banner at start-up; $false = off
$script:BannerStyle  "unicode" = the box-drawing art; "ascii" = plain
characters that work in any console font
$script:BannerColor  console colour name (Cyan, Green, Yellow, Magenta ...)
The art itself is the $uni (box-drawing) and $asc (plain) lines inside
function Show-Banner. If the script is ever saved without its UTF-8 BOM the
app switches to the plain version automatically instead of showing garbage.
After loading, both the review and render consoles print a short status
line; closing the console window closes the app.

### Video Encoders

- **$script:Encoders** — Table of drop-down choices (HandBrake -e name and the `--encoder-preset` used). Add a row for AV1 etc.
- **$script:AutoOrder** — Order Auto-detect tries encoders.
- **Test-Encoder** — The 2-second test encode run by Validate.

### Handbrake Arguments

Function Build-HbArgs assembles the command (section 9). Function
Get-RangeArgs creates the start/stop values.

## 14. SAFETY GUARANTEES

- Source videos are only read, never changed, moved or deleted.
- Output files are never overwritten; a free name is always chosen.
- Encodes are written to a temporary ".partial" file and renamed only when complete. The only files the program ever deletes are its own unfinished partial outputs after a confirmed failure or an abort.
- Review progress is saved after every action.
- The render queue state is saved after every job so it can resume.
- Closing is blocked while an encode is running.

## 15. TROUBLESHOOTING AND KNOWN LIMITS

- **"Preset not available"** — Export the preset from the HandBrake GUI (Presets > Export) and put the file in "Preset file".
- **Hotkey cannot be assigned** — Another program owns it (AMD Radeon Software and screen recorders are common). Pick another.
- **Time stays at "Waiting for** — The video is not open in PotPlayer yet, or
- **PotPlayer"** — PotPlayer was closed. Use "Reopen in PotPlayer".
- **Red "different file" warning** — PotPlayer's title does not contain the file name. Press "Reopen in PotPlayer".
- **Banner shows squares or "?"** — The console font has no glyphs for the box-drawing art. Set $script:BannerStyle to "ascii", or choose another console font.
- **Long wait at 0.00%** — HandBrake is scanning the source and seeking to the start point. This can take a minute or more.
- **Job shows Failed** — Open the log box and the job'`s .err.txt` file in the _logs folder. After fixing the cause, press "Retry failed jobs".

### Known Limits
- Subfolders are scanned only when "Include subfolders" is ticked.
- PotPlayer is the only supported player at present.
- Only the first drop is used if several folders are dropped at once.
- The program was developed without running on the target machines; report anything unexpected together with the render log files.

