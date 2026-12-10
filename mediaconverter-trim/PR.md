# Pull request description

Title: MediaConverter: apply start/end times to the selected file only

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `mediaconverter-trim` (not pushed yet). Based on `mediaconverter-convert-errors` ("MediaConverter: handle failed and cancelled conversions", to be merged first): only the last commit belongs to this PR. It needs the error handling of that PR because it ends the read loops on `B_LAST_BUFFER_ERROR` and returns errors from them.

The start and end time fields show the selected file's values; selecting a file fills in its length. But `_RunConvert()` read the fields once and used them for every file in the list. With a 4-second file selected, every other file was cut to 4 seconds. For a file with few key frames, the result was an unreadable file.

The cut itself was done in frames: `SeekToTime()` to the end time, then `CurrentFrame()`. The seek goes back to the key frame before that time, so the end of the file was lost even when the fields were left unchanged, up to a whole key-frame interval. Without a selection, the loop read `CountFrames()` frames, which is only an estimate for some formats: for a Matroska file it is one short, so the last frame was lost. The audio track used the times the video seek had changed.

Now:
- The times are used only for the selected file.
- Each track is read until its last buffer. Frames before the start time are decoded (from the key frame the seek went to) but not written, and reading stops at the first frame at or after the end time. Audio buffers are cut at the exact sample.
- An unchanged end field (the file's length rounded down to milliseconds) means "to the end".
- Each track is sought to the start time even when it is 0. The file info view may already have read the selected file's tracks, and the conversion then started in the middle of the file.

## Revert plan

Revert 5a2ab01. `mediaconverter-convert-errors` can stay; nothing else depends on this commit.

## How this was tested

The test input was a 100-frame, 25 fps MPEG-4 file made on RenkuOS, in which frame N shows the number N as a colour value. A probe program decodes the output and reports which source frames it contains. MediaConverter was driven through scripting (`hey`) on RenkuOS x86_64, converting to Matroska and MPEG-4 video, with the file selected:

| Start–end | Expected | main | this PR |
|---|---|---|---|
| 1000 ms – (unchanged) | frames 25..99 (75) | 24..97 (74) | 25..99 (75) |
| 1000 – 3000 ms | 25..74 (50) | 24..70 (48) | 25..74 (50) |
| 0 – 2000 ms | 0..49 (50) | 0..47 (48) | 0..49 (50) |
| unchanged | 0..99 (100) | 0..97 (98) | 0..99 (100) |
| no file selected | 0..99 (100) | 0..98 (99) | 0..99 (100) |

Batch: with the 4-second file selected and a second 20-second H.264 file in the list, main made the second output unreadable ("No handler"). With this PR, it has all 500 frames.

The audio cut could not be tested end to end: writing audio fails with every encoder on this RenkuOS version, on main too ("Error writing audio frames: General system error" for raw audio to WAV; see the note in the MediaConverter audit). It was checked by review: the cut is computed from the decoded buffer's start time and frame size.

The rest of the test run (quality slider, cancel, multi-track file, failing audio encoder, defaults) behaved the same as with `mediaconverter-convert-errors` alone. 

On a 32-bit Proxmox VM, MediaConverter built for x86_gcc2 (no warnings) gave the same frame counts (100 frames unchanged, 50 for 1000–3000 ms, 500 for the second batch file).

Assisted-by: Claude Opus 5.5
