# Pull request description

Title: ffmpeg: set the sample format and channel layout of audio frames to encode

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `ffmpeg-audio-frame-format` (not pushed yet).

Writing audio fails with every encoder in the ffmpeg media add-on: `BMediaTrack::WriteFrames()` returns "General system error" and the file is left with only its header. MediaConverter shows "Conversion completed" anyway, so for example a WAV converted to WAV is 78 bytes.

`AVCodecEncoder::_EncodeAudio()` calls `av_frame_unref()` on its frame before it fills in each buffer. That also resets the frame's sample format to -1 and clears its channel layout. The frame does not own the samples (they are set with `avcodec_fill_audio_frame()`), so `avcodec_send_frame()` copies them into a new buffer, and `av_frame_get_buffer()` refuses a frame without a format or a channel layout with `AVERROR(EINVAL)` (libavutil/frame.c, FFmpeg 6.1). So every audio frame was refused.

This sets the format, sample rate and channel layout from the codec context after the unref. The video path does not unref its frame and is unchanged.

What this does not fix, each a separate change:
- AAC and AC-3 still fail with "Initialization failed": their encoders only take planar samples, which the add-on does not offer.
- FLAC in Matroska and Ogg still fails: the writer writes the container header before the encoder is opened, so it has no FLAC header data for it (Haiku Trac #18233).
- Nothing drains the encoder at the end (`BMediaTrack::Flush()` only reaches the writer), so FLAC loses its last block or two.

Related: Haiku Trac #9616 (MediaConverter writes tiny audio files) and #18233. Upstream Haiku has the same code.

## Revert plan

Revert 843ab4d. Nothing else depends on it; audio encoding goes back to failing.

## How this was tested

Built for x86_64 and for x86_gcc2 (both the gcc2 primary and the x86 secondary add-on), no warnings. Each build was installed as a test add-on in `~/config/non-packaged/add-ons[/x86]/media/plugins/`, which the Media Kit loads before the system one, and removed afterwards.

A test program wrote 2 seconds of 16-bit stereo audio through `BMediaFile` with every writable file format and audio encoder the system offers (18 pairs), and another decoded each file. Results were the same on x86_64 and on both 32-bit add-ons:

| Format, encoder | main | this PR |
|---|---|---|
| WAV, raw audio | "General system error", 78-byte file | 352878 bytes, all 88200 frames decode |
| Matroska, raw audio | "General system error", unreadable | all 88200 frames decode |
| WAV, FLAC | "General system error" | written, decodes (end lost, see above) |
| AVI, FLAC | "General system error" | written, decodes (end lost, see above) |
| Matroska/Ogg/MPEG/DV, FLAC | "General system error" | same (#18233) |
| any, AAC or AC-3 | "Initialization failed" | same (planar formats) |

A Matroska file with 50 MPEG-4 video frames and raw audio decodes completely on both tracks.

MediaConverter, unchanged binary: a 10-second WAV converted to WAV with raw audio gives 1764078 bytes and all 441000 frames (main: 78 bytes), on x86_64 and x86_gcc2. A 20-second Matroska file with H.264 video and float audio converted to Matroska with MPEG-4 video and raw audio gives both tracks in full. The MediaConverter test suite (15 cases: quality, trim, cancel, multi-track, defaults, names) gave the same results as without this change, except the case that converts a WAV to WAV with raw audio. That case now succeeds and keeps all 441000 frames. Before, it was reported as "could not be converted". The case with FLAC in Matroska still fails, as described above.

Stress on x86_64: 10 minutes of audio as raw WAV, raw Matroska and Matroska with 15000 MPEG-4 frames all decode completely (26460000 audio frames); 400 short encodes in a row, no failure; no new crash in the syslog.

Assisted-by: Claude Opus 5.5
