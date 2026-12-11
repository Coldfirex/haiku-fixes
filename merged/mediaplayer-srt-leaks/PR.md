# Pull request description

Title: MediaPlayer: keep the last SRT subtitle, fix small leaks

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `mediaplayer-srt-leaks`.

`SubTitlesSRT` only adds a subtitle when an empty line follows its text. If the `.srt` file ends right after the last subtitle's text, without a final empty line, that subtitle is lost. It now adds the pending subtitle at the end of the file too.

`ReadLines()` didn't check the buffer it decodes the file into, and ignored decoding errors. When decoding failed, the text was the uninitialised buffer. It now uses the file as it is in that case; most SRT files are UTF-8 anyway.

Three small leaks, once per window:
- `MainWin` never deleted its `PlaylistObserver` and `ControllerObserver`. They are now deleted at the end of the destructor, after the playlist is gone and the controller's thread has exited, so nothing can notify them any more.
- `PlaylistListView` never deleted its drop context menu.

## Revert plan

Revert e458f10. Nothing else depends on it.

## How this was tested

`SubTitlesSRT.cpp` from main and from this PR was compiled into a small test program on RenkuOS x86_64, which asks for the subtitle shown at 1.5 s, 3.5 s and 5.5 s:

| File | main | this PR |
|---|---|---|
| 2 subtitles, no line ending after the last text | `first`, nothing, nothing | `first`, `last line`, nothing |
| 3 subtitles, CRLF line endings | `first`, `second`, `third` | the same |
| Latin-1 text (`café`) | `café`, `end`, nothing | the same |

To exercise the destructor change, MediaPlayer with this PR opened a playlist and was quit through scripting 10 times, half of them while playing. It exited cleanly every time.

On a 32-bit Proxmox VM, the test program built with gcc2 and with gcc 15 gave the same results. With MediaPlayer built for x86_gcc2, the 10-run quit test also ended with 10 of 10 clean exits.

Assisted-by: Claude Opus 5.5
