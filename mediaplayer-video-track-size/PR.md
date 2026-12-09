# Pull request description

Title: MediaPlayer: do not write past the video buffers on a track switch

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `mediaplayer-video-track-size`.

MediaPlayer sizes its video buffers once, from the video track the nodes were connected with. Selecting another video track in the same file doesn't reconnect them, but the new track's frames are still produced at the new track's own size:

- **Another video stream.** `MediaTrackVideoSupplier` decodes a larger track past the end of the buffer. Its rows also stay wider than requested, so `ReadFrame()` switched the decoder's format again on every frame.
- **A cover image shown as an extra video track** (an image file with the same name as the video). `ImageTrackVideoSupplier` copies a whole buffer's worth of bytes out of the bitmap, reading far past the end of a smaller image.

This PR:

- When the decoded frame doesn't fit, decodes it into a separate buffer and copies the part that fits. The decoder format is switched only when the rows are narrower than requested.
- Copies images row by row, clipped to both sizes, with the uncovered area black. It only copies when both sides are 32-bit RGB; otherwise the producer sends a black frame instead of garbage.

Reconnecting the nodes at the new size would be better and is left as a TODO.

## Revert plan

Revert 800ed86. Nothing else depends on it.

## How this was tested

Laptop, x86_64, real display. MediaPlayer was built from main, as is and with this change. A test file was played and track switches were sent to the window. A screenshot was taken after each switch, and MediaPlayer was checked to still answer scripting.

- **320x240 video plus a 64x48 cover image, switched to the image:** main shows red stripes on black, because it read about 300 KB out of a 12 KB bitmap. With this PR the image appears at the top left and the rest is black.
- **320x240 video plus a 1920x1080 image:** with this PR the image's top-left part is shown.
- MediaPlayer kept running and answering after every switch, with main and with this PR.

The decoded-stream path could not be exercised. In a file with a second video stream of a different size, selecting that stream sets up a new decoder, but the picture keeps showing the first stream, with main and with this PR. That looks like a separate problem. This path is covered by review only.

Also builds with x86_gcc2, without warnings.

Assisted-by: Claude Opus 5.5
