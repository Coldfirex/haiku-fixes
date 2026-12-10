# ffmpeg: pass video encoders' codec header to the writer too

**Depends on #1164** (this branch is stacked on #1153, #1154, #1156, #1157, #1160 and #1164; only the last commit, "ffmpeg: pass video encoders' codec header to the writer too", belongs to this PR). It extends the codec header path from #1156 to video. #1164 is only needed for the Vorbis tests.

Theora video couldn't be written to Ogg Video or Matroska, and in AVI it was written without its header data. MediaConverter offered Theora for all three. FFmpeg refused the stream with "No extradata present", so every Ogg Video conversion with Theora failed.

The cause is the same as in #1156, but for video: video codecs were opened only at the first `Encode()`, after the writer had already written the file header. So a video encoder's header data never reached the file. Theora keeps its three header packets there.

Changes:
- `AVCodecEncoder` now opens video codecs in `_Setup()` too, as it does for audio since #1156, and passes the header data the same way. The frame size message stays audio-only.
- Opening a codec again after a parameter change (MediaConverter's `SetQuality()` does this) allocated a new video frame buffer over the old one. The frame is now released first, keeping the frame counter that `_Setup()` set.

Not changed: the encoders still don't use FFmpeg's global-header mode. MPEG-4 in Matroska keeps its headers in the stream, as before, so all other files stay byte-identical.

## Revert plan

Revert this commit. Nothing depends on it. Theora in Ogg Video and Matroska will fail again.

## How this was tested

Built libmedia and the ffmpeg add-on for x86_64, x86_gcc2 and x86, with no new warnings.
- The add-ons were installed as test add-ons and removed afterwards.
- The test libmedia was loaded only by the test processes.

**Every writable file format with every video encoder** (50 frames of video only, x86_64), written once with #1164 and once with this PR, then compared byte for byte:
- Theora now writes and decodes (50 frames) in Ogg Video, Ogg and Matroska. Before, it failed with "No extradata present".
- Theora in AVI now carries its header data: the stream header grows from 40 to 3,350 bytes, and all 50 frames decode.
- Every other file is byte-identical. The only exceptions are Matroska files, which differ in 43–44 header bytes; writing the same file twice with the same build gives that same difference (Matroska's random IDs).
- Format and encoder pairs that failed before still fail the same way, for example DV at 320×240 and MPEG-4 in Ogg.

**With audio, 10 s each:**

| File | Video | Audio |
|---|---|---|
| Ogg Video, Theora + Vorbis | 250 frames | 10 s, 440 Hz |
| Ogg Video, Theora + FLAC | 250 frames | 10 s, 440 Hz |
| Matroska, Theora + Vorbis | 250 frames | 10 s, 440 Hz |

**32-bit, x86_gcc2 and x86**, 2 s with audio:
- Theora + Vorbis in Ogg Video and Matroska now write and decode.
- MPEG-4 + AC-3 in AVI, MPEG-1 + MP3 in MPEG, and MPEG-4 + FLAC in Matroska are identical to the files from #1164, apart from the Matroska IDs.

**MediaConverter**, converting the 20 s test Matroska file to Ogg Video with Theora and Vorbis: 1.2 MB, 500 video frames, and 20 s of audio matching the input.

**Suite.** The MediaConverter test suite (15 cases) gives the same results as with #1164.

Assisted-by: Claude Opus 5.5
