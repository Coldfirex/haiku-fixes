# Pull request description

Title: MediaPlayer: fix crashes when switching video tracks

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `mediaplayer-video-track-size`.

Switching video tracks crashes MediaPlayer in two ways.

**Buffer size.** MediaPlayer sizes its video buffers once, from the video track the nodes were connected with. Selecting another video track in the same file doesn't reconnect them, but the new track's frames are still produced at the new track's own size:

- **Another video stream.** `MediaTrackVideoSupplier` decodes a larger stream past the end of the buffer. Its rows also stay wider than requested, so `ReadFrame()` switched the decoder's format again on every frame.
- **A cover image shown as an extra video track** (an image file with the same name as the video). `ImageTrackVideoSupplier` copies a whole buffer's worth of bytes out of the bitmap, reading far past the end of a smaller image.

**A deleted supplier.** `Controller::SelectVideoTrack()` handed the current supplier to an `ObjectDeleter` before creating the new one. When creating the new one fails, the current supplier is deleted while the producer is still reading from it ("pure virtual method called"). This happens when switching back to the first stream of a file with two video streams.

This PR:

- When a decoded frame doesn't fit, decodes it into a separate buffer and copies the part that fits. The decoder format is switched only when the rows are narrower than requested.
- Copies images row by row, clipped to both sizes, with the uncovered area black. It only copies when both sides are 32-bit RGB; otherwise the producer sends a black frame instead of garbage.
- Makes `SelectVideoTrack()` create the new supplier first, and keep the current one if that fails.

Reconnecting the nodes at the new size would be better and is left as a TODO.

A second video stream still isn't displayed after this PR: its decoder returns "last buffer" for every frame. That is a separate problem.

## Revert plan

Revert both commits, 800ed86 and 8efab35. They don't depend on each other and nothing else depends on them.

## How this was tested

MediaPlayer was built from main, as is and with this PR, for x86_64 (on a laptop) and for x86_gcc2 (on a 32-bit Proxmox VM). Each run plays a test file, switches to video track 2 and back, and quits. A run counts as a crash if debug_server logged one in the syslog. 4 runs per file:

| File | x86_64 main | x86_64 this PR | x86_gcc2 main | x86_gcc2 this PR |
|---|---|---|---|---|
| 320x240 video + 64x48 cover image | 0 | 0 | 4 (segment violation) | 0 |
| 320x240 video + 1920x1080 cover image | 0 | 0 | 0 | 0 |
| 320x240 + 640x480 streams (testsrc, green) | 0 | 0 | 4 (segment violation) | 0 |
| 320x240 + 640x480 streams (testsrc, testsrc2) | 2 (segment violation) | 0 | 4 (segment violation) | 0 |

With only the buffer-size commit, x86_gcc2 still crashed on both two-stream files with "pure virtual method called" (4 of 4 and 3 of 4 runs). A test build that logged failed track selection showed `SelectVideoTrack(0)` failing in every run. The second commit fixed this.

Screenshots after switching to the 64x48 cover image on x86_64: main shows red stripes on black, because it read about 300 KB out of a 12 KB bitmap. With this PR the image appears at the top left and the rest is black. The 1920x1080 image is shown cropped.

Assisted-by: Claude Opus 5.5
