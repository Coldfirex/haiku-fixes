# media: pass the encoder's codec header data to the writer

**Depends on #1153 and #1154** (this branch is stacked on them; only the last commit, "media: pass the encoder's codec header data to the writer", belongs to this PR). Merge those first.

FLAC can't be written to Matroska or Ogg, and AAC can't be written to Matroska: `WriteFrames()` fails with "General system error", and FFmpeg logs "Error parsing AAC extradata" or "No extradata present". These file formats store the codec's header data (FLAC STREAMINFO, AAC AudioSpecificConfig) in the file header. FFmpeg's encoders create that data when the codec is opened. `AVCodecEncoder` opened its codec on the first `Encode()`, but `BMediaFile::CommitHeader()` had already written the file header by then. Also, an encoder had no way to pass anything to the writer except chunks. This is Haiku Trac #18233, which is still open, and upstream has the same code.

Changes:
- Media Kit (private API only):
  - `ChunkWriter` gets a virtual `AddTrackInfo()` with a default that returns `B_NOT_SUPPORTED`.
  - The `MediaWriter`'s chunk writer forwards it to `MediaWriter::AddTrackInfo()` for its stream.
  - `Encoder` gets a non-virtual `WriteTrackInfo()` that calls it.
  - Only libmedia implements `ChunkWriter`.
- ffmpeg add-on:
  - `AVCodecEncoder` now opens audio codecs at the end of `_Setup()`, which `SetUp()` and `SetEncodeParameters()` both call. It passes the codec's extradata to the writer with a private track info code.
  - `AVFormatWriter::StreamCookie::AddTrackInfo()` stores the data in the stream's codec parameters. It returns `B_NOT_ALLOWED` once the header is written.
  - If the codec cannot be opened, `Encode()` still reports the error, as before.
  - `_Setup()` now marks its new codec context as not opened. Before, a second `_Setup()` after an earlier open could leave a fresh context marked as open. Nothing hit that case, because the codec was only opened on the first `Encode()`.
- Video encoders are unchanged.

The ffmpeg add-on now needs the libmedia from the same build: it links against the new `Encoder::WriteTrackInfo()`. Both ship in the same package.

Still not working, and not part of this PR:
- AAC in MPEG: FFmpeg's MPEG-PS muxer does not take AAC.
- AC-3 in Ogg and DV: these fail at the writer; see #1154.
- The end-of-stream drain of the encoder: the last partial frame is still lost. That is a separate change.

## Revert plan

Revert this commit. #1153 and #1154 can stay, and nothing else uses the new `ChunkWriter`/`Encoder` methods. FLAC in Matroska/Ogg and AAC in Matroska will fail again as described above.

## How this was tested

Built libmedia and the ffmpeg add-on for x86_64 and x86_gcc2 (gcc2 primary and x86 secondary), with no new warnings.
- The add-ons were installed as test add-ons in `~/config/non-packaged/add-ons[/x86]/media/plugins/`.
- The test libmedia was loaded only by the test processes.
- Both were removed afterwards.

A test program wrote 2 seconds of a 16-bit stereo 440 Hz sine (peak 0.244) with every writable format and audio encoder pair. Another program decoded each file as float and measured the peak, RMS and frequency of each channel.

| Format, encoder | before (#1153 + #1154) | with this PR |
|---|---|---|
| Matroska, FLAC | General system error | written; 0.244 peak, 440.0 Hz |
| Ogg, FLAC | General system error | written; 0.244 peak, 440.0 Hz |
| Matroska, AAC | "Error parsing AAC extradata" | written; 0.250 peak, 434.7 Hz (AAC is lossy) |
| WAV/AVI/Matroska/MPEG with AC-3, raw audio, FLAC in WAV/AVI | written | unchanged |

x86_64, gcc2 and x86 gave the same results.

MediaConverter:
- x86_64:
  - 20-second Matroska file (MPEG-4 video, float audio) to Matroska with MPEG-4 and FLAC, and to Matroska with MPEG-4 and AAC: both have 500 video frames, and the audio's peak, RMS and frequency match the input.
  - The AAC conversion at audio quality 10% and 100% gave 0.94 MB and 1.16 MB files.
- gcc2: a 10-second WAV to WAV (raw), to Matroska with FLAC and to Matroska with AAC: all match the input (440 Hz, peak 0.244).
- MediaConverter test suite (15 cases): three cases that failed before (they write FLAC to Matroska) now succeed. The other 12 are unchanged.

Stress on x86_64:
- 10 minutes each of FLAC and AAC in Matroska with 15000 MPEG-4 frames, and of FLAC in Ogg: all three decode to 440.0 Hz with the input's level, and all 15000 video frames are there.
- 200 short AAC-in-Matroska and 200 short FLAC-in-Ogg encodes in a row: no failure.
- No new crashes in the syslog.

Compatibility: the new libmedia with the old system add-on still writes video. Its raw audio still fails, as it did before #1153.

Assisted-by: Claude Opus 5.5
