# ffmpeg: give the writer the audio encoder's frame size

**Depends on #1157** (this branch is stacked on #1153, #1154, #1156 and #1157; only the last commit, "ffmpeg: give the writer the audio encoder's frame size", belongs to this PR). Merge those first. The change uses the encoder-to-writer track info path from #1156.

AVI files with FLAC audio are huge. Two seconds of FLAC in AVI take 2 MB instead of 31 KB, and 10 seconds of MPEG-4 video with FLAC take 11.4 MB instead of 0.93 MB.

FFmpeg's AVI muxer derives an audio stream's time base from the codec's frame size, which `AVFormatWriter` never set. For codecs whose frame length FFmpeg can't tell from the codec alone, like FLAC, the time base fell back to one sample. The muxer then filled the gap between two packets with one empty chunk per sample: 87582 chunks for 20 FLAC frames, nearly all of them also listed in the index. AC-3 wasn't affected, because FFmpeg knows its frame length. Upstream Haiku has the same code.

Changes:
- `AVCodecEncoder` now passes the opened codec's frame size to the writer, with a second private track info code. `AVFormatWriter` stores it in the stream's codec parameters before the header, as FFmpeg's own tools do with `avcodec_parameters_from_context()`.
- When drained, the FLAC encoder emits a packet with no data. It carries only side data (the final STREAMINFO) and is timed at the end of the stream. With a time base of one FLAC frame, that packet got the same time stamp as the short last frame, and the AVI muxer refused it ("non monotonically increasing dts"), so `Flush()` failed. The encoder's drain (from #1157) now skips packets without data. The writer takes no side data anyway.

## Revert plan

Revert this commit. Nothing depends on it. FLAC in AVI will be huge again.

## How this was tested

Built libmedia and the ffmpeg add-on for x86_64 and x86_gcc2 (gcc2 primary and x86 secondary), with no new warnings.
- The add-ons were installed as test add-ons and removed afterwards.
- The test libmedia was loaded only by the test processes.

A test program wrote 2 s of a 16-bit stereo 440 Hz sine with each writable format and audio encoder pair. Each file was decoded and measured, and its AVI chunk list was read with a small RIFF lister.

| File | before | with this PR |
|---|---|---|
| AVI, FLAC, 2 s | 2,132,764 bytes, 87,582 chunks in movi | 31,276 bytes, 20 chunks |
| AVI, MPEG-4 + FLAC, 10 s | 11,440,300 bytes, 438,154 chunks | 932,908 bytes, 346 chunks |
| AVI, AC-3 | 39,378 bytes, 58 chunks | unchanged |
| WAV, Matroska, Ogg (FLAC, AAC, AC-3, raw) | | same sizes, same decoded audio |

- The decoded audio (frame count, peak, RMS, 440 Hz) is the same as before in every file. The reader still drops the short last FLAC frame; that's #1159.
- No muxer errors and no `Flush()` error on x86_64 or x86_gcc2. The first version, without the empty-packet skip, showed the dts error on both.
- The x86 add-on gave the same sizes with the first version.
- The AVI header now reports 442,368 audio frames for 10 s. That is the packet count × 4608, so it includes the short last frame as a full one, which is the same as files from FFmpeg's command-line tool.
- MediaConverter: the 20 s test Matroska file (MPEG-4 video, float audio) converted to AVI with MPEG-4 and FLAC gives 1.1 MB (692 chunks), 500 video frames, and audio matching the input.
- MediaConverter test suite (15 cases): the same results as with #1157.

Assisted-by: Claude Opus 5.5
