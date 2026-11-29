# Cepheus

**A companion app for [HandBrake](https://handbrake.fr/), the open source video transcoder.**

> [!CAUTION]
> This documentation explains every single element of the workflow and UI in excruciating PhD-level nerdism. Read at your own discretion!

_And yes, I know there are probably other tools that do something similar, and do it better, but I wasn't able to find anything suited specifically to my needs, so this is what I came up with._

## Contents

1. [What the app is for](#1-what-the-app-is-for)
2. [Requirements](#2-requirements)
3. [Files and how to launch them](#3-files-and-how-to-launch-them)
4. [Typical workflow](#4-typical-workflow)
5. [Review window](#5-review-window)
6. [Selection rules](#6-selection-rules)
7. [Settings window](#7-settings-window)
8. [Export dialog and the export file](#8-export-dialog-and-the-export-file)
9. [Render queue window](#9-render-queue-window)
10. [How a scene becomes a HandBrake command](#10-how-a-scene-becomes-a-handbrake-command)
11. [Output naming and containers](#11-output-naming-and-containers)
12. [Files the app creates and where](#12-files-the-app-creates-and-where)
13. [Options you can change in the code](#13-options-you-can-change-in-the-code)
14. [Safety guarantees](#14-safety-guarantees)
15. [Troubleshooting and known limits](#15-troubleshooting-and-known-limits)

## 1. What the app is for

The purpose of this app is to provide an easy, intuitive and fast way to set up video files for transcoding via HandBrake into several video formats, unaltered or altered.

It's not meant for a small number of files. Its main goal is to streamline the processing of hundreds or thousands of video files by keeping only the footage you want, and batch encoding **_only_** those parts with HandBrake.

For example, the current use of the tool is transcoding old wedding footage from the original unedited 4K `.mp4` files into more storage-friendly, edited 1080p `.mkv` files. The original files are large and probably won't be used anymore, but it's hard to delete so many years of work, and "just in case" some footage needs to be kept. Of course, this tool can be used for all kinds of videos.

As an alternative use case: transcoding TV shows, where you don't need intros and credits. You could encode new stuff without those parts without using proper editing software. 

Instead of transcoding files in their entirety, with this tool one or several scenes can be selected from a file to be preserved, while everything else is cut. It's sort of halfway between HandBrake and a dedicated video editing software like Premiere. 

This tool can be used on a single system to do everything, or on one system to review the files (for example, a main system with a large display) and on another system to process them (for example, a file storage/rendering server).

**Clankers were used to write _SOME_ of this app.**

## 2. Requirements

This app uses HandBrake CLI, not the GUI. The GUI is only needed if you want to create and export your own presets; an example preset is included in this repository. The specific CLI version is [HandBrakeCLI 1.10.1](https://github.com/HandBrake/HandBrake/releases/download/1.10.1/HandBrakeCLI-1.10.1-win-x86_64.zip). (The zip file for this version is included in this repository.)

For this app to function, a video player is necessary. The current player of choice is [PotPlayer](https://potplayer.tv/) (personal preference: it has a nice GUI and several features that made it the player of choice for this project). For other media players to work (like VLC) the app code needs to be rewritten (one of the big clankers could do it easily if so inclined).

This app is meant for Windows 10 (it runs on the Windows PowerShell 5.1 that is built in). Other Windows versions **_may_** work, but all my systems use Linux/Windows 10, so other versions of Windows have not (and will not) be tested.

HandBrake is an independent open source project by the HandBrake team. Cepheus is not affiliated with HandBrake or PotPlayer.

## 3. Files and how to launch them

This app has two launchers and one script:

| File | What it is |
|---|---|
| `Cepheus - Video Scene Review.cmd` | Launcher for the scene reviewer. Intended to be used on the **viewing PC**. You watch each video in PotPlayer and mark the start and end of every scene worth keeping. Nothing is encoded here. The result is a small "export" file (`.json`). |
| `Cepheus - Video Render Queue.cmd` | Launcher for the renderer. Intended to be used on the **file server/render machine**. It reads the export file, checks it, and encodes each kept scene with HandBrakeCLI, one at a time (or several in parallel), using the server's own file paths. The viewing PC can be switched off while this runs. |
| `Cepheus - Main Core.ps1` | The program itself. Both launchers start this script. |

> [!NOTE]
> Original videos are only ever **read**. The app never modifies or deletes them.

Keep the `.ps1` and its `.cmd` files in the same folder, and double-click the `.cmd`. The review window also has a **Render queue...** button, so the render half can be used from the viewing PC too, if you ever want to. The review half needs PotPlayer; the render half needs HandBrakeCLI and your preset.

## 4. Typical workflow

**To view and pre-process the files**

1. Start `Cepheus - Video Scene Review.cmd`.
2. Click **Select source folder...** (or drag a folder onto the window). Local folders, network (UNC) paths and mapped drives all work. **By default only the top-level folder is scanned. There is a toggle for this: the _Include subfolders_ checkbox (see [Top bar](#top-bar) or 2.1 in the picture).**
3. When all files are loaded, the "PotPlayer not connected" status message disappears, and the file name, location, current playtime, total playtime and "PotPlayer connected" message appear instead. The playlist on the right of the window gets populated with all the files in the folder, and PotPlayer launches automatically.

   <img width="1154" height="530" alt="Review window right after a folder is loaded, with PotPlayer connected" src="https://github.com/user-attachments/assets/35facc4a-d7f7-4489-a59d-b2c2502e5e0d" />

4. Watch the files in PotPlayer. For every scene to keep: press **A** at the start point, **B** at the point where you want the scene to end, then **C** to confirm the scene. Repeat as needed.
5. Press **D** when the video is finished. The next video in the playlist opens automatically.
6. When done (or whenever you want a snapshot) click **Export for server...**. Choose where to save the `.json` file, the preset name and the format.

   <img width="581" height="225" alt="Export dialog with file path, preset name and output format" src="https://github.com/user-attachments/assets/0728467e-e6c7-4171-8178-c55401b5a70f" />

**To process the files** (on a separate rendering machine/file server, or on the same machine)

1. Start `Cepheus - Video Render Queue.cmd`, or click **Render queue...** in the review window.
2. Choose the export file, the server's local source folder and an output folder. Click **1. Validate / build queue**.
3. Click **2. START queue**.

   <img width="1059" height="327" alt="Render queue window with the START queue button" src="https://github.com/user-attachments/assets/763ca83d-aa5e-4435-b706-8a0ccfeba021" />

4. Inspect the finished files yourself before deleting any originals.
5. Back on the viewing PC, press **Refresh (F5)** so the playlist only shows what is left. If you scan the same folder again with some files already deleted, those files disappear from the playlist to avoid errors.

> [!NOTE]
> If you opened the render queue with the **Render queue...** button, keep the review window open: the render window belongs to the same program, so closing the review window closes both. Closing is blocked while a render is running. Use `Cepheus - Video Render Queue.cmd` if you want the render window on its own.

**[Short tutorial video on app usage and workflow](https://www.youtube.com/watch?v=ZCIFIAOBhC4)**
-

## 5. Review window

The entire window looks like this:

<img width="1041" height="716" alt="The entire review window" src="https://github.com/user-attachments/assets/cbefc505-d439-4d8e-be74-3410e4b0c46c" />

### Top bar

<img width="1044" height="77" alt="Review window top bar" src="https://github.com/user-attachments/assets/3fe5423a-54d6-440f-835b-5b2003247f2f" />

- **Select source folder...** — Pick the folder with the videos to review. Supported types: `mp4`, `mkv`, `avi`, `mov`, `wmv`, `m4v`, `mpg`, `mpeg`, `ts`, `m2ts`, `webm`, `flv`, `vob`, `3gp`. Opening a folder resumes at the first video that is not yet marked complete.
- **Refresh (F5)** — Rescans the same folder and rebuilds the playlist from the files that are still there. Deleted files drop out, new files appear. If the open video is still present it stays open; if it was deleted, the app moves to the first unfinished video. Review records for deleted files stay in the project file (they just stop being listed or exported). If a deleted file had unconfirmed scenes you get a warning. The F5 key on the keyboard does the same.
- **Include subfolders** — A checkbox that toggles whether subfolders are scanned for videos (the setting is remembered). Files are then listed with their relative path, e.g. `Season1\ep01.mp4`. Ticking or unticking it rescans the open folder at once; reviewed work is kept in the project file even for files that drop out of the list. The Recycle Bin and System Volume Information folders are skipped, and unreadable subfolders are ignored.
  Notes: the render queue's **Server source folder** must be the matching top folder, since each job keeps its relative path. Files with the same name in different subfolders get output names ending in `_2`, `_3`, so nothing is overwritten.
- **(folder path label)** — Shows the current source folder. You can also drop a folder anywhere on the window; it behaves exactly like the button.
- **Render queue...** — Opens the render queue window ([section 9](#9-render-queue-window)).
- **Export for server...** — Opens the export dialog ([section 8](#8-export-dialog-and-the-export-file)).
- **Settings...** — Opens the settings window ([section 7](#7-settings-window)).

### Current video area

<img width="1035" height="104" alt="Current video area with file name, path and playback time" src="https://github.com/user-attachments/assets/0a2a5544-3266-44cf-87c2-9e24c03d1cbe" />

- **Large file name** — The video being reviewed.
- **Grey path line** — Its full path.
- **Player status line** — Live playback time and total length, read from PotPlayer about 2.5 times a second. Shows "PotPlayer connected" when everything matches. It turns red with "(!) PotPlayer seems to show a different file" if PotPlayer's window title does not contain the current file name (for example, if you changed videos inside PotPlayer by hand). It is a warning only; capture still works.
- **Pending A / Pending B** — The start and end times you have captured but not yet confirmed with C.

### The four action buttons

Each button also shows its hotkey.

<img width="1034" height="74" alt="The four action buttons A, B, C and D" src="https://github.com/user-attachments/assets/78a4aeec-2bcd-4c9c-b444-88ea5569bcb2" />

- **A - SET START** — Stores the current PotPlayer time as the start.
- **B - SET END** — Stores the current time as the end.
- **C - END SCENE** — Confirms the pending A/B pair as one kept scene. Does not change video.
- **D - FILE COMPLETE + NEXT** — Confirms everything for this video and opens the next one. See [section 6](#6-selection-rules) for the rules.

### Action status line

<img width="188" height="27" alt="Action status line" src="https://github.com/user-attachments/assets/775fd2f7-1f27-43ee-8dcc-fd35fae37891" />

Shows the last thing that happened with a timestamp, for example `C scene added: 01:50.196 - 11:25.756`. Useful when you use hotkeys and the window is not in front.

### Scenes list

<img width="692" height="363" alt="Scenes list" src="https://github.com/user-attachments/assets/0a43f508-e281-4bbb-9408-e879552626c8" />

Shows **all** scenes in the whole project, not just the current video. Columns: File, #, Start, End, Length, Status.

- **editing** — Scenes of the video you are currently working on (its rows are highlighted pale yellow), whether or not the video was completed before.
- **confirmed** — Scenes of videos you finished with D.
- **draft** — Scenes of other videos that have had scenes selected but have not yet been completed with D.

<img width="668" height="65" alt="Scene status examples: editing, confirmed and draft" src="https://github.com/user-attachments/assets/c44406a3-0c97-4f3a-b028-e28f84e2b72f" />

Double-click a row to open that video in PotPlayer at the scene's start. Select a row and press the Delete key (or the delete button) to remove it.

### Files list

<img width="348" height="347" alt="Files list (playlist)" src="https://github.com/user-attachments/assets/e4c04530-ea83-4db8-acfd-0ccbad5dff40" />

The playlist. Each row shows `[done]` or `[    ]`, then the file name and, in brackets, the number of scenes. Double-click a row to open that video. Videos open from the beginning (0:00), not from PotPlayer's remembered position.

### Bottom buttons and options

<img width="1021" height="38" alt="Bottom buttons and options" src="https://github.com/user-attachments/assets/335a5cd2-3e8d-4855-be19-76b8b7847f14" />

- **Delete selected scene** — Removes the highlighted scene (asks first). If the video was already completed, press D again to confirm the corrected version.
- **Previous video** — Opens the previous file in the playlist.
- **Next video (no completion)** — Opens the next file **without** marking this one done.
- **Reopen in PotPlayer** — Loads the current video into PotPlayer again.
- **[ ] Global hotkeys on** — Turns the global hotkeys on or off.
- **[ ] Keep this window on top** — Keeps the review window above other windows.

### Bottom lines

<img width="1033" height="45" alt="Progress line and save line" src="https://github.com/user-attachments/assets/92b3b688-2f55-4d8d-8698-ee00873bda2c" />

- **Progress line** — "Reviewed X of Y files | N confirmed scenes | time retained".
- **Save line** — When the project was last saved, and where.

## 6. Selection rules

- **A and B both set** — Only the footage between starting point A and ending point B is kept and transcoded. Everything else is left out of the output (the original file is never touched).
- **A only** — Keep from A to the natural end of the video.
- **B only** — Keep from the beginning (0:00) to B.
- **Neither set** — The scene is rejected (a message explains).

The start must be earlier than the end, otherwise the scene is refused. You can add as many scenes per video as you like (repeat A, B, C).

**C** (hotkey **Ctrl+E**) ends the current scene selection but doesn't finish the video. So if you want to split one long file into several shorter files, mark points A and B, press C to finalize the scene after every start/end pair, then select the next scene.

**D** confirms the **_whole_** video. If you press D with unconfirmed A/B times it asks whether to discard them. If you press D with no scenes it asks whether to mark the video "reviewed, nothing to keep". Completed videos can be reopened and corrected; pressing D again replaces the earlier selection with the latest one.

**Drafts and pending A/B times are saved automatically after every action, so closing the program (or a crash) does not lose work.**

### Default hotkeys

The hotkeys are global: they work while PotPlayer is in front.

| Hotkey | Action | What it does |
|---|---|---|
| **Ctrl+Q** | A (start) | Marks starting point A (the video will be transcoded from this point). |
| **Ctrl+W** | B (end) | Marks ending point B (the video will be transcoded up to this point). |
| **Ctrl+E** | C (end scene) | Finalizes the A/B selection for the current scene and allows another scene to be selected. |
| **Ctrl+R** | D (file complete + next) | Marks the video as "done" (all scenes are selected) and opens the next video in the playlist. |

A short system sound plays when a hotkey action succeeds. By default the hotkeys are only active while PotPlayer or the review window has focus, so Ctrl+W, Ctrl+R and so on keep working normally in other programs.

_The Q/W/E/R keys were chosen for ergonomics: they are easy to hit with the left hand while holding Ctrl, leaving the right hand free to scroll through the video in PotPlayer._

**_ALL HOTKEYS CAN BE RE-DEFINED IN THE SETTINGS MENU FOR CUSTOM CONTROL OPTIONS._**

## 7. Settings window

Opened with the **Settings...** button in the review window.

<img width="578" height="365" alt="Settings window" src="https://github.com/user-attachments/assets/a096bd6a-695a-47b0-8e78-24fa9a3ab159" />

- **Four shortcut boxes (A, B, C, D)** — Click a box and press the key combination you want. A modifier (Ctrl, Alt or Shift) is required unless you use an F-key. Two actions cannot share a shortcut. The program test-registers each shortcut and tells you if Windows or another program already owns it (for example, AMD Radeon Software uses some Ctrl+Shift combinations), including the Windows error number.
- **Reset to defaults** — Restores Ctrl+Q / W / E / R.
- **PotPlayer** — Path to `PotPlayerMini64.exe`, with a "Browse" button.
- **Default output format** — MKV, MP4, MOV or WebM. MKV is the default. This is the starting choice in the export dialog. The format chosen at export is stored in the export file, and the render queue window follows the export file, so a different default here (for example MP4) ends up pre-selected in the render queue window as well. It can still be changed there; the choice is not locked.
- **Hotkeys only active while PotPlayer or this window is focused** — On by default. Turn it off to make the hotkeys work system-wide.
- **Save / Cancel**

Settings are saved in `%APPDATA%\VideoSceneReview\settings.json`.

**_For more ergonomic button mapping custom control surfaces may work. Tourbox Elite Controller has been tested with custom button definitions via Tourbox Software, but other control surfaces (like [macropads](https://ae-pic-a1.aliexpress-media.com/kf/S9ed8ead26ae84c12aaee3c95ba5c21f0D.jpg)) have not been tested, though purely theoretically they should work_**

## 8. Export dialog and the export file

The **Export for server...** button first checks every completed video: the source must still exist, every scene must have a start before its end, and so on. Videos that are not completed are left out (you are told how many). Overlapping scenes, and scenes ending after the known video length, produce warnings.

**Dialog fields**

- **Export file (.json)** — Where to save the export. A Browse button is available. You are asked before an existing file is replaced.
- **HandBrake preset name** — Stored in the export. It must match a preset the server's HandBrakeCLI can find.
- **Output format** — MKV / MP4 / MOV / WebM. Output names in the export get this extension.
- **Export / Cancel**

The export file contains, per completed video: relative path, file name, size, modified time, duration, status, and every scene (number, start and end in milliseconds and as text, proposed output name). It also stores the preset name, container and naming rule. Paths are **relative** to the source folder, so the file works on the server even though the server's folder path is different. This is for cases where the viewing PC and the rendering PC are two separate machines.

The export file has a name like `VideoReviewExport_20261128_2317.json`.

> [!IMPORTANT]
> The export file is a snapshot made for the server. It is **not** the same as `VideoReviewProject.json`, which is the app's own working file (unfinished drafts, pending times, unreviewed videos). Always import the export file into the render window.

## 9. Render queue window

### Fields (top to bottom)

<img width="1048" height="237" alt="Render queue fields" src="https://github.com/user-attachments/assets/9716fdb9-2aeb-4bf5-b4a2-46f5cc0b36e8" />

- **Export file (.json)** — The export to import. Browse, press Enter in the box, or drag the `.json` onto the window.
- **Server source folder** — The folder that holds the videos **on the server**. Pre-filled if the review PC's path also exists on this machine. Browse, or drop a folder on the box.
- **Output folder** — Where finished files are written. Never the source folder unless you confirm it. Created if missing. Finished files go directly in it (no subfolders).
- **`HandBrakeCLI.exe`** — Path to HandBrakeCLI. Default: `C:\Tools\HandBrakeCLI-1.10.1-win-x86_64\HandBrakeCLI.exe`
- **Preset file (optional)** — A preset `.json` exported from the HandBrake GUI (Presets > Export); an example preset is included in this repository. If empty, the program first looks for the preset built in to the CLI, then in the GUI's saved presets. Fill it in if validation says the preset is not available.
- **Advanced: extra options** — Raw HandBrakeCLI options added **after** everything else, so they override the preset and the other fields. Pre-filled with `--previews 2:0`, which makes HandBrake decode only 2 preview frames while scanning the source (previews are not used by this app). This made scanning and start-up several times faster in testing. Older settings files get it added once automatically; delete it if you ever want the normal scan. Another example (to test software encoding): `-e x264 -q 22 --encoder-preset medium`. Not related to naming.
- **Output format** — MKV / MP4 / MOV / WebM. Follows the export file and can be overridden per run. Changing it renames the outputs and requires validating again. (WebM cannot hold H.264/AAC; you get a warning.)
- **Video encoder** — Overrides the encoder in the preset: AMD VCE, NVIDIA NVENC or Intel QSV (H.264 or H.265), software x264, Auto-detect (tries NVENC, then QSV, then VCE), or "Preset's own encoder" for no override. Needs a matching GPU and current drivers. **When you press Validate, a 2-second test encode proves the choice works; if it fails, the reason is shown and the queue is not started.** Default: AMD VCE - H.264.
- **Quality (RF/CQ)** — Optional number sent as `-q`. Works the same as in the HandBrake GUI: it controls the Rate Factor for compression under Constant Quality. Lower numbers mean higher quality and larger files. The typical range is 0 (highest quality/largest file) to 51 (lowest quality/smallest file); hardware encoders may interpret the number differently, so results are not directly comparable between encoders.
- **Parallel jobs** — 1 (default), 2, 3 or 4 HandBrake jobs at the same time. Important when using a hardware encoder: while one job is scanning/seeking the GPU is not utilized, so with this setting one job can encode while another seeks, and the total time to process a batch of videos drops. All jobs share the same GPU, CPU and disk, so more is not always faster: try 2 first. Hardware encoders may limit simultaneous sessions (consumer NVIDIA GPUs have historically capped concurrent encodes at 3, later raised to 5 by newer drivers; check NVIDIA's support matrix for your card). With software x264 each job already uses many cores, so gains are small. Can be changed while the queue runs; it applies to the next job that starts. The CMD window then shows one combined status line (`J3 43% | J4 Scanning...`).
  
> [!IMPORTANT]
> If you're encoding from an SMR HDD, leave this setting at 1 or 2. Using more workers can drastically slow down scanning/seek times on a SMR HDD, leading to longer overall processing time for the batch. CMR HDD's and SSD's should handle multiple separate scan/seek and encoding processes at the same time without issues.

- **[ ] Low CPU priority** — Runs HandBrake at "Below Normal" priority so the server stays responsive and doesn't chug. On by default.
- **Text before name** — Text placed in front of the default output name.
- **Text after name** — Text placed after the default name, just before the extension. Pre-filled with `_(processed)`. Letters, digits and symbols are accepted. Windows does not allow `\ / : * ? " < > |` in file names; those are replaced with `_` and validation warns.
- **Example: ...** — Live preview of the first output name.

### Buttons

<img width="1026" height="43" alt="Render queue buttons" src="https://github.com/user-attachments/assets/2839e975-c3f1-4c71-a0bb-39ef26f93755" />

- **1. Validate / build queue** — Checks everything (see below) and prepares the queue.
- **2. START queue** — Starts processing pending jobs. Enabled only after a successful validation.
- **Stop after current job(s)** — Lets the running encode(s) finish, then stops.
- **Abort running job(s)** — Stops all running encodes now (asks first). Partial files are discarded and the jobs go back to Pending.
- **Retry failed jobs** — Turns every Failed job back into Pending.
- **[ ] Keep PC awake while rendering** — Asks Windows not to sleep while the queue runs. OFF by default.

### Validation checks

<img width="196" height="45" alt="Validation result" src="https://github.com/user-attachments/assets/1ed0e9f8-6bc3-420b-82a3-25de144f0c84" />

- HandBrakeCLI exists and its version is read (shown in the log).
- The output folder exists or can be created, and is writable.
- The preset is available to HandBrakeCLI.
- A 2-second test encode proves the selected video encoder works.
- Each source file exists. The size must match the file you reviewed (a different size is an error: it was probably replaced). A different modified time is a warning.
- Scene times are valid; scenes ending after the video length are warned about.
- Output names do not overwrite anything (see [section 11](#11-output-naming-and-containers)).
- Free space on the output drive. Under 2 GB free is an error. If the worst-case total exceeds the free space you get a warning (real output is normally far smaller). Network output folders cannot be checked.
- Very long output paths (over 240 characters) are warned about.

### The job list

<img width="1060" height="260" alt="Job list" src="https://github.com/user-attachments/assets/6852d2e1-e563-40d7-ad78-7b841027b929" />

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

**Progress phases**

The _Progress / note_ column walks through these phases for every job:

| # | You see | What is happening |
|:---:|---|---|
| 1 | `Scanning source...` | HandBrake is reading the source file |
| 2 | `Starting (seeking to the start point)...` | HandBrake is positioning at the scene's start |
| 3 | **Percentage + ETA** | The actual encoding |
| 4 | `Muxing (finalizing)...` | The finished file is being written out |

> [!NOTE]
> The first two phases (scanning and seeking) can take **a minute or more**, so a job sitting at 0% is normal. Reducing previews to `2:0` accelerated this significantly; other optimizations may also be possible.

### CMD window

The black console window behind the program mirrors the log box, in colour:

<img width="883" height="463" alt="CMD window while rendering" src="https://github.com/user-attachments/assets/241d87aa-613e-4349-afa7-e4dd2b4f0eec" />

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

> [!TIP]
> To hide the grey HandBrake lines, set `$script:ConsoleVerbose = $false` near the top of the render section of the script. `$script:HbShowRx` is the filter that decides which HandBrake lines are shown.

### Log box

<img width="1059" height="164" alt="Log box" src="https://github.com/user-attachments/assets/a7c653a8-12c0-4642-a205-abdcd054f5b8" />

The box at the bottom of the window shows:

- Time-stamped events
- The **exact HandBrakeCLI command** for every job
- Results

On a failure it also shows HandBrake's last error text.

### Closing the window

<img width="346" height="138" alt="Dialog shown when closing the window during a render" src="https://github.com/user-attachments/assets/6771cba1-c4d7-4c5f-a8c3-bc2b5d779f7f" />

> [!WARNING]
> Closing is **blocked while a render is running**. Stop or abort the queue first.

In the review app, the render window **hides instead of closing**, so a running queue is never lost.

## 10. How a scene becomes a HandBrake command

For each scene the program runs HandBrakeCLI with these parts:

| Part | Meaning |
|---|---|
| `--preset-import-file "<preset file>"` | Only when a preset file is given |
| `-Z "<preset name>"` | Your preset |
| `-i "<source file on the server>"` | The source video |
| `-o "<output>.partial.<ext>"` | Temporary name while encoding |
| `-f <container>` | `av_mkv`, `av_mp4`, `av_mov` or `av_webm` |
| `--start-at pts:<start*90>` | Skipped if the scene starts at 0 |
| `--stop-at pts:<(end-start)*90>` | Skipped if the scene runs to the end |
| `-e <encoder> --encoder-profile auto --encoder-level auto --encoder-preset <p>` | From the **Video encoder** drop-down (not added for "Preset's own encoder") |
| `-q <quality>` | Only if Quality is filled in |
| `<advanced extra options>` | Last, so they override the preset |

### Notes

- Times use HandBrake's 90 kHz clock ("pts"): milliseconds x 90.
- HandBrake's `--stop-at` is a **duration** counted from `--start-at`, so the program sends end minus start, not the end time.
- A scene covering the whole video gets no start/stop arguments at all.
- Because the video is re-encoded, cuts are not limited to keyframes.

When HandBrake finishes cleanly, the temporary file is renamed to its final name. If the exit code cannot be read, the program falls back to HandBrake's own `Encode done!` message. If success cannot be confirmed, the file is **kept** as a `.partial` for you to inspect. Only a confirmed real failure removes the partial.

## 11. Output naming and containers

### Default names

- **One scene (or the whole video):** `<original name>.<ext>`. If the video is processed completely unchanged, or just one scene is selected, the original file name remains unchanged.
- **Several scenes from one video:** `<original name>_part_1.<ext>`, `<original name>_part_2.<ext>`, ... The files get incremental numbers automatically, in time order within the video.

The render queue then adds its **Text before name** / **Text after name** (the latter is pre-filled with `_(processed)`). Clear or change those boxes for other naming. The final name is built like this:

```
<text before><default name without extension><text after>.<ext>
```

### Collisions

An existing file is **_never_** overwritten. If a name is taken, the next free name is used: `name.mkv`, `name_2.mkv`, `name_3.mkv` and so on. The name is re-checked at the moment the encode finishes.

### Containers

The ones HandBrakeCLI 1.10 lists: MKV (default), MP4, MOV and WebM.

## 12. Files the app creates and where

| Path | Purpose |
|---|---|
| `<source folder>\VideoReviewProject.json` | The review working file: confirmed scenes, drafts, pending times. Written after every action. Needed to continue or correct a review. |
| `<your chosen path>\VideoReviewExport_<date>_<time>.json` | The export for the server ([section 8](#8-export-dialog-and-the-export-file)). |
| `<export>.json.queue.json` | Render job states, so the queue can resume after a restart. Reloading the same export restores Done and Failed jobs. |
| `<export>.json.log.txt` | Running log of the render window. |
| `<export>.json_logs\job001.out.txt`, `job001.err.txt`, ... | HandBrake's own output for each job (progress and messages). |
| `%APPDATA%\VideoSceneReview\settings.json` | Review settings: hotkeys, PotPlayer path, default format, preset name, last export path, include subfolders. |
| `%APPDATA%\VideoRenderQueue\settings.json` | Render settings: folders, HandBrakeCLI path, preset file, extra options, encoder, quality, parallel jobs, low priority, keep awake, name text. |

Deleting a `settings.json` file restores that part's built-in defaults.

## 13. Options you can change in the code

Open `Cepheus - Main Core.ps1` in Notepad (or any editor). Save it as **UTF-8 with BOM** and keep a copy of the original. Search for the names below.

### Defaults near the top of the script

| Name | What it does |
|---|---|
| `$script:DefaultOutputFormat = "mkv"` | Default container. Use `"mkv"`, `"mp4"`, `"mov"` or `"webm"`. A format saved in Settings overrides this. |
| `$script:OutputFormats` | The table of containers offered (Key, Label, HandBrake name, file extension). Add or remove rows to change what the drop-downs list. |
| `$script:PotPlayerExe` | Default PotPlayer location. |
| `$script:PresetName` | Default HandBrake preset name written into exports (`"Default File Reducer No Filter"`). **The default preset is included in this repository.** |
| `$script:Extensions` | Video file types the review app scans for. |
| `$script:IncludeSubfolders` | Whether subfolders are scanned by default (`$false`). |
| `$script:HotkeysEnabled` | Whether global hotkeys start switched on (`$true`). |
| `$script:HotkeysOnlyInPlayer` | `$true` = hotkeys only active while PotPlayer / the review window has focus; `$false` = system-wide. |

### Default hotkeys

- Function `Get-DefaultHotkeys`. Each line is Action, Mods, Vk.
- **Mods:** Alt = 1, Ctrl = 2, Shift = 4 (add them: Ctrl+Shift = 6).
- **Vk:** the key's virtual-key code (A-Z are 65-90, digits 48-57, F1-F12 112-123).
- Current: Ctrl + Q (81), W (87), E (69), R (82).
- Hotkeys saved in Settings override these. Delete `%APPDATA%\VideoSceneReview\settings.json` to apply new code defaults.

### Render window defaults

Search for `$script:S = [ordered]@{ ... }` (or for `HbExe`):

- `HbExe` — default HandBrakeCLI path.
- `OutputFolder`, `ServerRoot`, `PresetFile` — start empty.
- `ExtraArgs` — starts empty; a one-time step pre-fills `--previews 2:0`.
- `Parallel` — `1` (range 1-4).
- `Encoder` — `vce_h264` (a key from `$script:Encoders`).
- `EncQuality` — empty = keep the preset's quality value.
- `LowPriority` — `$true`. `KeepAwake` — `$false`.
- `NamePrefix` — starts empty. `NameSuffix` — empty in the code; pre-filled with `_(processed)` on first run.
- `$script:RqPresetName` — preset name used if the export has none.

Values saved by the window (the render `settings.json`) override these.

### Thresholds and behaviour

Search for the text shown:

| Search for | What it controls |
|---|---|
| `$timer.Interval = 400` | How often the review window reads PotPlayer (milliseconds). |
| `$gateTimer.Interval = 150` | How fast hotkeys switch on/off with focus. |
| `$rqTimer.Interval = 1000` | How often the render queue checks progress. |
| `-lt 2GB` | Minimum free space (validation and before each job). |
| `-gt 240` | Output path length that triggers a warning. |
| `"BelowNormal"` | Priority used when Low CPU priority is on. |
| `[double]$DurationMs - 50` | A scene ending within 50 ms of the video's end is treated as "to the end" (no stop-at). |
| `604800000` | Largest playback time accepted from PotPlayer (7 days, in milliseconds). |
| `+ 1000` (in `Validate-Queue`) | A scene ending more than 1 s after the known video length produces a warning. |
| `-gt 2` (modified-time check) | Seconds of tolerance before a "modified time differs" warning. |

### Naming rules

- Function `Get-OutputName` builds the default names (`base` and `base_part_N`; `_(processed)` is the default of the render queue's "Text after name" box).
- Function `Apply-JobFormat` adds the before/after text and the extension.
- Function `Get-FreeName` produces the `_2`, `_3` collision names.

### Player interface (advanced)

`Get-PlayerValue` reads PotPlayer with window messages `0x5004` (position) and `0x5002` (duration). `Open-InPlayer` starts videos with `/current` and `/seek=`. These are the only places that depend on PotPlayer, which is where support for another player could be added.

### App name and window titles

Near the top of `Cepheus - Main Core.ps1`:

- `$script:AppName` — main window title, message boxes, review console title.
- `$script:AppVersion` — text after the name in the main title (`""` = none).
- `$script:RenderName` — render window title, its message boxes, its console title.

The settings folders (`%APPDATA%\VideoSceneReview`, `%APPDATA%\VideoRenderQueue`) and the export file format name are internal and are deliberately not renamed.

### Launch banner (console window)

Near the top of `Cepheus - Main Core.ps1`, right after the `param` line:

| Name | What it does |
|---|---|
| `$script:ShowBanner` | `$true` = print the banner at start-up; `$false` = off. |
| `$script:BannerStyle` | `"unicode"` = the box-drawing art; `"ascii"` = plain characters that work in any console font. |
| `$script:BannerColor` | Console colour name (Cyan, Green, Yellow, Magenta, ...). |

The art itself is the `$uni` (box-drawing) and `$asc` (plain) lines inside function `Show-Banner`. If the script is ever saved without its UTF-8 BOM, the app switches to the plain version automatically instead of showing garbage. After loading, both the review and render consoles print a short status line; closing the console window closes the app.

### Video encoders

- `$script:Encoders` — Table of drop-down choices (HandBrake `-e` name and the `--encoder-preset` used). Add a row for AV1 and so on.
- `$script:AutoOrder` — The order Auto-detect tries encoders.
- `Test-Encoder` — The 2-second test encode run by Validate.

### HandBrake arguments

Function `Build-HbArgs` assembles the command ([section 10](#10-how-a-scene-becomes-a-handbrake-command)). Function `Get-RangeArgs` creates the start/stop values.

## 14. Safety guarantees

- Source videos are only read, never changed, moved or deleted.
- Output files are never overwritten; a free name is always chosen.
- Encodes are written to a temporary `.partial` file and renamed only when complete. The only files the program ever deletes are its own unfinished partial outputs after a confirmed failure or an abort.
- Review progress is saved after every action.
- The render queue state is saved after every job so it can resume.
- Closing is blocked while an encode is running.

## 15. Troubleshooting and known limits

| Problem | What to do |
|---|---|
| **"Preset not available"** | Export the preset from the HandBrake GUI (Presets > Export), or use the example preset included in this repository, and put the file in "Preset file". |
| **Hotkey cannot be assigned** | Another program owns it (AMD Radeon Software, Nvidia Software and screen recorders are common). Pick another. |
| **Time stays at "Waiting for PotPlayer"** | The video is not open in PotPlayer yet, or PotPlayer was closed. Use "Reopen in PotPlayer". |
| **Red "different file" warning** | PotPlayer's title does not contain the file name. Press "Reopen in PotPlayer". |
| **Banner shows squares or "?"** | The console font has no glyphs for the box-drawing art. Set `$script:BannerStyle` to `"ascii"`, or choose another console font. |
| **Long wait at 0.00%** | HandBrake is scanning the source and seeking to the start point. This can take a minute or more. |
| **Job shows Failed** | Open the log box and the job's `.err.txt` file in the `_logs` folder. After fixing the cause, press "Retry failed jobs". |

### Known limits

- Subfolders are scanned only when "Include subfolders" is ticked.
- PotPlayer is the only supported player at present.
- Only the first folder is used if several folders are dropped at once.
- The author's systems use AMD hardware, so AMD VCE is the encoder that has been tested. The NVENC and QSV options are included but have not been tested on real hardware.
- The software is currently in version 3.41, it's working and does what's needed, but it has not been 100% fault tested, so bugs and glitches may occur.
