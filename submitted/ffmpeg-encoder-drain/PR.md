# media: drain the encoder when a track is finished

**Depends on #1153, #1154 and #1156** (this branch is stacked on them; only the last commit, "media: drain the encoder when a track is finished", belongs to this PR). Merge those first.

The end of every encoded audio track is lost. `AVCodecEncoder` buffers audio until it has a whole codec frame, and FFmpeg's encoders hold packets back: FLAC one block, AAC its priming frames. Nothing tells the encoder that the stream has ended, because `BMediaTrack::Flush()` only flushes the writer. Two seconds of 44.1 kHz audio come out as:
- FLAC: 82944 frames of 88200, losing up to two blocks (about 0.2 s);
- AC-3: 87552 frames;
- AAC: 87040 frames.

Upstream Haiku has the same code; `AVCodecEncoder.h` even says "TODO: Turns out we need Flush() after all".

Changes:
- Media Kit (private plugin API):
  - `Encoder` gets a virtual `Flush()` that does nothing by default. It takes the vtable slot of `_ReservedEncoder1()`.
  - The old symbol stays, for both gcc2 and current mangling, and returns `B_OK`. Encoder add-ons built before this change still load, and calling `Flush()` through the old slot does what the default `Flush()` does.
  - `BMediaTrack::Flush()` flushes the encoder before the writer.
  - `BMediaFile::CloseFile()` flushes the encoders of all tracks before it closes the writer, for applications that don't call `Flush()`. A second `Flush()` does nothing.
- ffmpeg add-on: `AVCodecEncoder::Flush()` does three things.
  - It encodes what is left in the FIFO as a last short frame. FFmpeg pads that frame for codecs that need whole frames.
  - It drains the codec and writes every packet it still holds.
  - After it, `Encode()` returns `B_NOT_ALLOWED`.
- Video encoders are not drained. The ones the add-on offers don't hold frames back as it sets them up: all 15000 frames of a 10-minute MPEG-4 track are there, before and after this change.

Not changed, found while testing: the reader loses the last FLAC frame when decoding. `AVCodecDecoder` doesn't drain FFmpeg's decoder at the end of the stream, and the FLAC decoder is frame-threaded. The files written now contain every sample: 2 seconds of FLAC are 20 frames, the last with 648 samples. Reading them still returns 19 × 4608 = 87552 frames. That will be a separate decoder change.

## Revert plan

Revert this commit. #1153, #1154 and #1156 can stay. Nothing else uses `Encoder::Flush()`, and the reserved slot goes back to doing nothing. Encoded audio tracks will lose their end again.

## How this was tested

Built libmedia and the ffmpeg add-on for x86_64 and x86_gcc2 (gcc2 primary and x86 secondary), with no new warnings.
- The add-ons were installed as test add-ons in `~/config/non-packaged/add-ons[/x86]/media/plugins/`.
- The test libmedia was loaded only by the test processes.
- Both were removed afterwards.

A test program wrote 2 seconds (88200 frames) of a 16-bit stereo 440 Hz sine. Each file was written twice:
- once calling `BMediaTrack::Flush()` and then `CloseFile()`;
- once calling only `CloseFile()`.

Both gave identical files. The files were then decoded and the frame count, peak, RMS and frequency measured:

| Encoder (file) | before | with this PR |
|---|---|---|
| AC-3 (WAV, AVI, Matroska) | 87552 frames | 89088 (the input, padded to whole 1536-sample frames) |
| AAC (Matroska) | 87040 | 90112 (the input plus encoder priming and padding) |
| FLAC (WAV, Matroska, Ogg) | 82944 | 87552 when read back. The file has all 88200 samples; the reader drops the last frame, see above |
| raw audio (WAV) | 88200 | 88200, unchanged |

x86_64, gcc2 and x86 gave the same results. The peak and RMS match the input.

More checks:
- Lengths 0.01 s, 0.5 s and 3.3 s: AC-3 and AAC cover the whole input.
- `WriteFrames()` after `Flush()` returns "Operation not allowed".
- The stock (old) system add-on with the new libmedia: it loads on x86_64 and gcc2 and writes video. The `Flush()` call through its old vtable slot is harmless.
- MediaConverter:
  - x86_64: a 10 s WAV to WAV with AC-3 gives 442368 frames, which is all 441000 plus padding.
  - x86_64: 20 s Matroska to Matroska with MPEG-4 and FLAC, and with MPEG-4 and AAC: 500 video frames, and the audio has one more FLAC block or the whole AAC input. Level and frequency match the input.
  - gcc2 MediaConverter (WAV to WAV with AC-3): same result as on x86_64.
- MediaConverter test suite (15 cases): the same as with #1156, except that the three FLAC conversions now have one more block, 880128 frames instead of 875520.

Stress on x86_64:
- 10 minutes each of AC-3, AAC and FLAC in Matroska with 15000 MPEG-4 frames: AC-3 and AAC have the whole input, and all files decode at 440.0 Hz with all video frames.
- 300 encodes of random length (0.05 to 5 s) per codec: no failure. AC-3 and AAC always cover the whole input. FLAC always reads back as whole blocks; inputs shorter than one block read as empty, which is the reader issue above.
- No new crashes in the syslog.

Assisted-by: Claude Opus 5.5
