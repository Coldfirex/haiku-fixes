# Pull request description

Title: ffmpeg: convert audio for encoders that take another sample format

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `ffmpeg-audio-planar` (not pushed yet). Based on #1153 ("ffmpeg: set the sample format and channel layout of audio frames to encode"), which should be merged first. Only the last commit belongs to this PR. Without #1153 no audio encoder works at all, so this change could not be tested on its own.

AAC and AC-3 cannot be used to write audio: `BMediaFile::CreateTrack()` succeeds, but the first `WriteFrames()` fails with "Initialization failed". Their FFmpeg encoders only take planar samples (32-bit float, one plane per channel). `AVFormatWriter` looked for the caller's sample format in the codec's list. If the format wasn't there, it switched the caller to the first format in the list. It had no case for planar formats, so it returned `B_MEDIA_BAD_FORMAT` for them.

Switching the caller's format was a problem even where it worked. For FLAC with float input it switched the caller to 16-bit, and the caller had to adapt. MediaConverter does re-negotiate its decoder after `CreateTrack()`, but it keeps the buffer it allocated for the first format. Also, for a codec that does not list its sample formats, the loop read a NULL list.

The conversion now happens in `AVCodecEncoder`, with libswresample, which the add-on already uses for decoding:
- `encoder_sample_format()` (EncoderTable.cpp) picks a format for the codec. That is the caller's format if the codec takes it, otherwise its planar variant if the codec takes that, otherwise the codec's first format. Codecs that do not list their formats get the caller's format.
- If the picked format is not the caller's, `_Setup()` creates a resampling context (same rate and channel layout, only the sample format changes). `_EncodeAudio()` then converts each buffer into a buffer the frame owns.
- The writer keeps the caller's format and only records the codec's format in the stream parameters.

AC-3 can now be written to WAV, AVI, Matroska and MPEG files. AAC still fails in Matroska and MPEG, because those muxers need the codec's header data and the writer does not get it (Haiku Trac #18233). That is the next change.

## Revert plan

Revert the last commit. #1153 can stay, and nothing else depends on this change. Without it, AAC and AC-3 go back to "Initialization failed".

## How this was tested

Built for x86_64 and x86_gcc2 (gcc2 primary and x86 secondary add-ons), with no warnings. Each build was installed as a test add-on in `~/config/non-packaged/add-ons[/x86]/media/plugins/` and removed afterwards.

A test program wrote 2 seconds of a 16-bit stereo 440 Hz sine (peak 0.244) with every writable format and audio encoder pair. Another program decoded each file as float and measured, per channel, the peak, the RMS and the frequency (zero crossings with hysteresis). x86_64, the gcc2 add-on and the x86 add-on gave the same results:

| Format, encoder | #1153 only | with this PR |
|---|---|---|
| WAV, AVI, Matroska, MPEG with AC-3 | "Initialization failed" | written; 0.244 peak, 438.5 Hz on both channels |
| Matroska, MPEG with AAC | "Initialization failed" | encoder runs; muxer needs header data (#18233) |
| Ogg, DV with AC-3 | "Initialization failed" | encoder runs; writing fails ("General system error"). Neither container normally holds AC-3; not investigated |
| raw audio and FLAC (WAV, Matroska, AVI) | written | unchanged: same sizes, 440 Hz, 0.244 |

MediaConverter (stock binary), with the conversions checked the same way:
- 10-second 16-bit WAV to WAV with AC-3: 440832 frames, 439.7 Hz, peak 0.244, same as the input. Same result on x86_gcc2.
- 20-second Matroska with float audio to WAV with FLAC (float converted to 16-bit by the encoder now): peak, RMS and frequency match the input.
- The same file to Matroska and to AVI with MPEG-4 video and AC-3: 500 video frames; the audio's peak, RMS and frequency match the input.
- The MediaConverter test suite (15 cases) gave the same results as with #1153 alone.

Stress on x86_64:
- 10 minutes of AC-3 in WAV, and in Matroska with 15000 MPEG-4 frames: both decode to 440.0 Hz with the input's level.
- 200 short AC-3 encodes in a row: no failure.
- The #1153 stress run (10 minutes of raw audio and FLAC, 400 short encodes): unchanged.
- No new crashes in the syslog.

Assisted-by: Claude Opus 5.5
