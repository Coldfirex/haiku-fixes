# Pull request description

Title: MediaConverter: handle failed and cancelled conversions

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `mediaconverter-convert-errors` (not pushed yet).

MediaConverter reported "Conversion completed" and removed the file from the list in many cases where nothing usable was written:

- `_ConvertFile()` returned the audio track's result, so an error while writing the video track was hidden whenever the audio track worked.
- A failed `CreateTrack()` was only shown in the status line, and the file was converted without that track.
- Cancelling in the middle of a file returned `B_OK`: the cut-off output was kept, and the source was removed from the list.
- The output file was left on disk in all of these cases, and also when no track could be converted at all (for example "No audio" with "No video").
- The window always replaced the error in the status line with "Conversion completed".

`_RunConvert()` also kept `outFile` across loop iterations. `_ConvertFile()` deletes it, so when a later file's output could not be created, the next `_ConvertFile()` call got the deleted object. When the very first output could not be created, the loop never moved on and retried the same file forever. The new `BMediaFile` was never checked either.

Now:
- `outFile` is local to each iteration and checked with `InitCheck()`. A file whose output can't be created counts as failed, and the loop moves on.
- An error writing the video track, a failed `CreateTrack()`, `CommitHeader()` or `CloseFile()`, and a cancel during the file make `_ConvertFile()` fail. The incomplete output file is then removed, and the source stays in the list.
- The tracks are also released on the early error path.
- The window says how many files could not be converted ("Conversion completed, 1 file could not be converted").
- The loop's normal end no longer reports "Error converting" for the last file.

## Revert plan

Revert 1131c6d. The start/end time PR (`mediaconverter-trim`) is based on this one and must be reverted first if it was merged.

## How this was tested

MediaConverter was driven through scripting (`hey`) on RenkuOS x86_64:

| Case | main | this PR |
|---|---|---|
| Defaults (AVI, "No audio", "No video") | "Conversion completed"; unreadable `v100.avi` left | "1 file could not be converted"; no output; file stays in the list |
| Matroska + FLAC audio + MPEG-4 video (the audio encoder fails) | "Conversion completed"; unreadable output left | "1 file could not be converted"; no output; file stays |
| WAV + raw audio (the encoder fails) | "Conversion completed"; 78-byte WAV header left | "1 file could not be converted"; no output; file stays |
| Cancel 1 s into a 9000-frame file | "Conversion cancelled"; 1602-frame output left; file removed from the list | "Conversion cancelled"; no output; file stays |
| Normal conversions (quality, trim, batch, multi-track file) | completed | completed, same output |

The output-creation failure was not reproduced. Removing the output folder before or during a conversion doesn't reach it: the window notices the missing folder, shows an error and falls back to the home folder. That path was checked by review: it now counts as a failure instead of reusing the deleted `BMediaFile` or retrying the first file forever.

The audio failures in the table are in the ffmpeg encoder add-on and happen on main too (see the MediaConverter audit notes). This PR only makes MediaConverter report them.

On a 32-bit Proxmox VM, MediaConverter built for x86_gcc2 (no warnings) gave the same results in every case of the table.

Assisted-by: Claude Opus 5.5
