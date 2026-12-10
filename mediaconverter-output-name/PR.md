# Pull request description

Title: MediaConverter: keep the extension when making the output name unique

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `mediaconverter-output-name` (not pushed yet).

When the output file name was taken, `_CreateOutputFile()` added " 1", " 2", ... after the extension. Converting `clip.mkv` to Matroska in the same folder gave `clip.mkv 1`, which Tracker and other apps don't recognize by its extension. The number now goes before the extension: `clip 1.mkv`.

A name that starts with its only dot (`.hidden`) is now kept whole instead of becoming `.mkv`. A format without an extension no longer gets a trailing dot.

## Revert plan

Revert 0f40202. Nothing else depends on it.

## How this was tested

MediaConverter was driven through scripting (`hey`) on RenkuOS x86_64. Every conversion in the test run writes next to its input:

| Input, format | main | this PR |
|---|---|---|
| v100.mkv, Matroska | `v100.mkv 1` | `v100 1.mkv` |
| twoaudio.mkv, Matroska | `twoaudio.mkv 1` | `twoaudio 1.mkv` |
| a10.wav, WAV | `a10.wav 1` | `a10 1.wav` |
| .hid, Matroska | `.mkv` | `.hid.mkv` |
| clip.v2.mkv, Matroska | `clip.v2.mkv 1` | `clip.v2 1.mkv` |
| v100.mkv, AVI (no clash) | `v100.avi` | `v100.avi` |

The outputs decode the same as before (checked with a small probe program that reads every frame through BMediaFile). 

On a 32-bit Proxmox VM, MediaConverter built for x86_gcc2 (no warnings) gave the same names.

Assisted-by: Claude Opus 5.5
