# media: offer only encoders whose output the file format can hold

Applications were offered video encoders for audio-only file formats. With WAV or "Ogg Audio" selected, MediaConverter offered MPEG-4 and the other video encoders. Converting a video file to either format then failed in FFmpeg with "WAVE files have exactly one stream" or "Unsupported codec id", where it should have written just the audio. This is the "converts to WAV with video" part of Haiku Trac #9616.

`get_next_encoder()` matched encoders to a file format only by format family. Both variants now also skip an encoder whose output (encoded audio or encoded video) the file format doesn't declare with `B_KNOWS_ENCODED_AUDIO` or `B_KNOWS_ENCODED_VIDEO`. The TODO in both functions suggested exactly this, and this PR removes it.
- A file format that declares neither flag is not filtered, as before.
- A call without a file format is not filtered either.

The ffmpeg add-on's "Ogg Audio" format claimed it could hold encoded video. Only "Ogg Video" can, so this PR removes the video flag from "Ogg Audio". Reading Ogg files is unaffected, because the reader sets its own flags.

Independent of the other open Media Kit PRs. Upstream Haiku has the same code.

## Revert plan

Revert this commit. Nothing depends on it. Audio-only formats will offer video encoders again.

## How this was tested

Built libmedia and the ffmpeg add-on for x86_64, x86_gcc2 and x86, with no new warnings.
- The add-ons were installed as test add-ons and removed afterwards.
- The test libmedia was loaded only by the test processes.

**Encoder lists.** A small test program lists, for every writable file format, what both `get_next_encoder()` variants offer for raw audio and for raw video input, as MediaConverter's menus ask.
- With this PR, WAV and "Ogg Audio" offer no video encoders.
- Every other list is unchanged: AVI, DV, Matroska, MPEG, Ogg Video, and the audio lists of all formats.
- With no file format given, the same 4 audio encoders are listed.
- The results are the same on x86_64 and x86.

**MediaConverter** (the system binary, with the test libmedia), converting the 20 s test Matroska file (MPEG-4 video, float audio):
- With WAV or "Ogg Audio" selected, the video menu shows "None available".
- With the open audio PRs (#1153 to #1160) applied as well:
  - WAV with FLAC gives an audio-only file;
  - "Ogg Audio" with FLAC gives an audio-only file;
  - both decode to 20 s with the input's signal.
  - Before this PR, both conversions failed.
- On main alone, the audio write still fails for float input. That's the separate bug fixed by #1153.
- Matroska still offers MPEG-4 video.

**Suite.** The MediaConverter test suite (15 cases) gives the same results as without this PR.

Assisted-by: Claude Opus 5.5
