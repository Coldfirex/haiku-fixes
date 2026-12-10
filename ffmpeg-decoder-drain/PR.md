# ffmpeg: drain the audio decoder at the end of the stream

**Depends on the chunk cache PR ("media: return the reader's error when the chunk cache is empty"); merge that first.** Without it, the drain asks for a chunk after the end of the stream, and that read often returns "Out of memory" instead of "Last buffer".

Reading a FLAC file loses its last frame. Two seconds of audio (88200 frames) read as 87552 frames, and a FLAC stream shorter than one block (4608 samples, about 0.1 s) reads as no audio at all. FFmpeg's FLAC decoder is frame-threaded, so it holds decoded frames back. When there were no more chunks, `AVCodecDecoder` returned `B_LAST_BUFFER_ERROR` without telling the decoder that the stream had ended, and the frames it still held were lost. The video path already drains its decoder (`_FlushOneVideoFrameFromDecoderBuffer()`). Upstream Haiku has the same code.

Once the reader has no more chunks, `_DecodeNextAudioFrameChunk()` now sends the decoder an empty packet and returns the frames it still holds, one per call, until it has none. `SeekedTo()` already resets the decoder with `avcodec_flush_buffers()`, which ends the draining state, so reading works again after a seek.

This is independent of the encoder PRs (#1153, #1154, #1156, #1157). The test files were written with them, so the files are complete.

## Revert plan

Revert this commit. Nothing depends on it. FLAC reading will lose its last frame again.

## How this was tested

Built the ffmpeg add-on for x86_64 and x86_gcc2 (gcc2 primary and x86 secondary), with no new warnings.
- The add-ons were installed as test add-ons in `~/config/non-packaged/add-ons[/x86]/media/plugins/` and removed afterwards.
- Libmedia came with the chunk cache fix where noted.

Test files: a 16-bit stereo 440 Hz sine, written by the encoder with the drain from #1157. The test program read each file as float and measured the frame count, peak, RMS and frequency.

| File | stock add-on | with this PR |
|---|---|---|
| FLAC 2 s in Matroska, Ogg, WAV (88200 frames) | 87552 | 88200 |
| FLAC 0.5 s (22050) | 18432 | 22050 |
| FLAC 0.01 s (441) | no audio | 441 |
| FLAC 600 s (26460000) | 26459136 | 26460000 |

Peak (0.2441), RMS and frequency (440 Hz) match the input. x86_64, gcc2 and x86 gave the same counts.

Regressions: 43 files were read with both the stock add-on and this one on x86_64, with identical results except the FLAC files above. They covered:
- AAC and AC-3 in Matroska and WAV;
- raw WAV;
- the MediaConverter test media (Matroska with MPEG-4 video and float audio);
- all system sounds (Ogg Vorbis and WAV).

Seeking after the end: each file was read to the end, read again (0 frames), then read after a seek to frame 0 (the full count again) and after a seek to the middle. All worked as with the stock add-on, including Ogg Vorbis, AAC and AC-3, and FLAC now with the full count.

Short FLAC files were read back after the seek 200 times each on x86_64 and x86_gcc2, and 100 times on x86:
- With the chunk cache fix: no errors (x86_64 and x86_gcc2).
- Without it: 58 (x86_64) and 56 (x86_gcc2) of 200 reads ended with "Out of memory", and 25 of 100 on x86, which was tested only without the fix.

The MediaConverter test suite (15 cases), run with this add-on and the chunk cache fix, gave the same results as with the stock add-on and libmedia.

Assisted-by: Claude Opus 5.5
