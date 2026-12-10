# Pull request description

Title: MediaConverter: read the file info with a BMediaFile of its own

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `mediaconverter-info-own-file` (not pushed yet).

When a file in the list is selected, the info view loads its details with `MediaFileInfo::LoadInfo()`, which takes each track with `TrackAt()`, calls `DecodedFormat()` on it and then `ReleaseTrack()`. It did this on the `BMediaFile` stored in the list item, the same object the converter thread reads from. `TrackAt()` returns the cached `BMediaTrack`, so selecting the file being converted (after selecting another one) changed the decoded format of the track under the converter and then deleted it while the converter was still reading it.

The list stays clickable during a conversion, so this takes two clicks.

The info view now opens its own `BMediaFile` from the `entry_ref`, and compares refs instead of `BMediaFile` pointers to tell whether the selection changed. When the new file can't be opened, the previous file's info is now cleared.

## Revert plan

Revert 9cac4d3. Nothing else depends on it.

## How this was tested

MediaConverter was driven through scripting (`hey`) on RenkuOS x86_64. Two files were added: a 6-minute MPEG-4 file (9000 frames) and a 4-second one. Conversion to Matroska and MPEG-4 video was started, and 1 s later the script switched the selection between the two files 8 times, 0.3 s apart.

| Build | Result |
|---|---|
| main | MediaConverter aborted: `Assertion fctx->async_lock failed at libavcodec/pthread_frame.c:164`; partial output of about 2000 frames left behind |
| main + one other MediaConverter fix (5 builds) | 3 aborted the same way or hung. 2 finished with "Conversion completed", but the long file was cut at 2069 and 2133 of 9000 frames ("BMediaFile::ReleaseTrack track ... not found", then "decoder returned error ... Initialization failed") |
| this PR | Both files converted completely (8999 of 9000 frames: the last frame is lost on main too, see the start/end time PR) |

Repeated 3 times each: main failed in all 3 runs (aborted twice, silently cut the file at 2144 frames once); this PR converted the file completely all 3 times.

Showing the info outside a conversion, and clearing it when a file can't be opened, were checked by review only.

On a 32-bit Proxmox VM, MediaConverter built for x86_gcc2 (no warnings): main hung in the middle of the long file (487 of 9000 frames, the status never changed again); with this PR, 8999 frames.

Assisted-by: Claude Opus 5.5
