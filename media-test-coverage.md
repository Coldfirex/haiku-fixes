# Media test coverage review (2026-12-10, before the FFmpeg update)

Question: is our multimedia test suite complete enough to uncover the problems an FFmpeg update (6.1 -> current)
can cause? Short answer: no. It is good at what we built it for (encoding and MediaConverter), but an FFmpeg
update mostly risks reading and playback, which it barely covers, and it has no baseline to compare against.

## What exists

hf/mediaconverter-audit (ours, all scripted over ssh, x86_64 VM 108 / gcc2+x86 VM 109 / laptop):
- Encoding: every writable file format x audio encoder (aenc.sh, lossy-t.sh) and x video encoder (vh-t.sh),
  written by mcgen (synthetic 440 Hz sine, 16-bit stereo 44.1 kHz; moving-ramp RGB32 video), decoded back and
  measured: frame counts, peak/RMS/frequency (mcachk), PSNR against the source frames (mcpsnr), RIFF chunk
  layout (rifflist). Byte compares between builds. 3 architectures.
- Encoder internals: sample format/planar conversion, codec header data, drain, frame size, stress runs
  (600 s files, hundreds of random-length encodes), encoder threads (mccpu).
- MediaConverter app: mcbase.sh, 15 cases driven by scripting (quality, trim, batch, cancel, multi-track,
  selection races, defaults, audio write failure, name clashes, dot names) + mcnight.sh (output folder removed,
  read-only folders, alerts), mc14330.sh (format changes in one session).
- Reading, narrow: end of stream (FLAC decoder drain, chunk cache: mcchunk), seeking to 0 and the middle and
  re-reading (mcseek), whole-file decode counts (mcprobe).
- In-tree src/tests/kits/media: manual demos (play an MP3, write MPEG-2 frames as PNGs), a MediaFormats
  iteration unit test. No pass/fail checks of decoding, seeking or writing.

## Gaps, by risk for the FFmpeg update

1. Decoding real-world files (highest risk, nearly untested). Our only inputs are files we wrote ourselves:
   MPEG-4 part 2, MPEG-1/2, MJPEG, DV, Theora; FLAC, AAC, AC-3, Vorbis, MP3, PCM - simple synthetic content.
   Not covered at all: H.264, HEVC, VP8/VP9, AV1 (dav1d), Opus, WMA/WMV, ALAC, AMR, real MP3/AAC from other
   encoders; MP4/MOV, WebM, FLV, ASF, MPEG-TS demuxing of foreign files; B-frame reordering, open GOPs, variable
   frame rate, interlaced, odd sizes, 10-bit and 4:2:2/4:4:4 pixel formats, alpha, 5.1/7.1 and mono audio,
   8/24/32-bit and float audio, sample rates other than 44.1 kHz, multiple audio tracks, subtitles/data tracks,
   cover art (attached pictures), chapters. The FFmpeg update changes exactly these paths (AVFormatReader
   probing and stream mapping, AVCodecDecoder, pixel/sample conversion in gfx_util, swscale, swresample).
2. No baseline and no pass/fail. Results are text we diff by hand; baselines mix suite versions (res-all.txt
   predates the audio-fail case). An update needs: record everything on the current FFmpeg, re-run after,
   get a list of differences. Without that, changes in output go unnoticed unless they are crashes.
3. Seeking. mcseek checks seek-to-0 and one middle seek. Not covered: SeekToTime/SeekToFrame with each flag
   (closest forward/backward, keyframe only), many positions, per container, seek near the end, seek then
   decode accuracy (which frame comes out), audio seek precision, FindKeyFrameForFrame/Time.
4. Metadata and timing. CountFrames/Duration are printed, never checked; nothing checks start times
   (monotonic, gaps, first-frame offset), A/V alignment, frame durations, BMediaFile metadata (GetMetaData:
   title/artist/copyright), codec info strings, encoded format details (bit rates, frame sizes, field rates).
5. Robustness. No fuzzing of damaged/truncated files. Today a stock-written file with a failed audio track
   crashed mcprobe twice, found by accident. Crash popups also stop unattended runs: debug_server can be set
   to "report" for our test executables only (~/config/settings/system/debug_server/settings,
   executable_actions), which saves a report and ends the program without asking.
6. MediaPlayer and other consumers. Playback is the main use of the decoders and has no automated test:
   open/play/seek/switch tracks/stop through scripting, position advancing, audio/video output nodes,
   playlists. Also not covered: BSoundPlayer/BFileGameSound file playback, BMediaDecoder, streaming through
   BAdapterIO/HTTP (MediaPlayer URLs), Tracker/Deskbar info (file type sniffing via the reader's Sniff()).
7. Encoder inputs. Encoders only get 16-bit stereo 44.1 kHz and RGB32 at 320x240/720p: no mono, 5.1, 8/24/32/
   float input, 48/96/22.05 kHz, other video sizes (odd widths, 4K), other color spaces, very short (1 frame) and
   very long video, encode parameter changes in the middle (SetEncodeParameters), GetParameterView.
8. Leaks and long runs. Audio encode stress exists; nothing opens/decodes/closes thousands of files watching
   team memory and areas, and nothing runs long playback.
9. Performance. No decode speed baseline per codec; an update can change speed (threads, asm) unnoticed.
10. Architectures. Encode matrices run on x86_64, gcc2 and x86; reading tests mostly x86_64 only. gcc2 uses a
   different FFmpeg build path - a decode corpus run there matters.

## What I'd build before the update (proposal)

A. mediatest: one differential harness (C++ tool + driver script), run on every architecture.
   For each file of a corpus it records, as stable text: reader and codec info, track formats, CountFrames,
   Duration, metadata; a full decode with a checksum per video frame (RGB32) and per audio buffer (float),
   start times; seeks at fixed positions with each flag (resulting time + checksum of the frame decoded
   there); chunk-level reads (sizes, key flags). Run once on the current FFmpeg = baseline; after the update,
   a compare step lists every difference (expected ones get explained, the rest are bugs).
B. Corpus: about 100-150 files from FFmpeg's FATE sample suite (fate-suite.ffmpeg.org) chosen for the codecs
   and containers above, plus our generated files. Downloaded by a script with a checksum list, not committed
   to hf (hf is public; FATE samples have mixed licences). About 1-2 GB.
C. Crash/hang catching: debug_server "report" for the test tools, timeouts on every step, a fuzz pass
   (truncations and random byte changes of each corpus file) counting crashes and hangs.
D. Keep and fold in what exists: the encode matrices (into the same baseline/compare), the MediaConverter
   suite (one current baseline), the 3-architecture runs.
E. MediaPlayer smoke test by scripting: open each corpus file, play a few seconds, seek, switch audio track,
   check the position advances and nothing crashes.
F. Performance and leaks, smaller: decode speed per codec (mccpu), open/close loop with memory watch.

Order: A-C are the core; D is mostly wiring; E and F are optional but cheap once A exists.

## Integration with the system's existing tests (2026-12-10)

What exists in the tree and CI today:
- src/tests/kits/media: libmediatest.so, a CppUnit add-on run by UnitTester (built with "jam unittests",
  not shipped in images). It holds 7 small fixtures (MediaFormats iteration, buffers, time codes...); nothing
  reads, decodes, seeks or writes a file. The other media tests are manual demos (play MP3, MPEG-2 -> PNG).
- CI (pr-gate, nightly, test-build via image.yml) builds x86_64, x86_gcc2h and arm64 and boots each image in
  QEMU (TCG). boot-check.sh only watches the serial log for the banner, failure markers and an optional
  REQUIRE string. No test runs inside the booted system.

Proposed layers:
1. In-tree CppUnit round-trip tests in libmediatest.so (no corpus): write files with BMediaFile/BMediaTrack
   for each writable format and encoder (mcgen's patterns), read them back and assert frame counts, durations,
   PSNR / audio level and pitch above thresholds, seek results (mcseek), end-of-stream (mcchunk), header data.
   Deterministic, all architectures, must build with gcc2. Small separate PRs; each gives later media PRs a
   named regression run (REVIEW.md §3 "smoke pass + relevant stress run").
2. src/tests/kits/media/mediatest (SimpleTest): the differential decode tool (layer A of the proposal),
   corpus outside the tree, run on the test machines before and after the FFmpeg update. Per-architecture
   baselines; exact checksums only for bit-exact decoders, tolerances (PSNR, max error) for float audio and
   SIMD-dependent conversion.
3. Later, a CI job (proposal to the group, not pr-gate at first): a nightly/manual workflow that adds the
   unit tests, mediatest and a small corpus to a test image (second disk), boots it in QEMU, runs them from a
   boot script and prints "MEDIATEST PASS"/failures to the serial log with debug_printf(); boot-check.sh's
   REQUIRE gates on it. CI corpus: short clips generated on the Linux runner with its own ffmpeg (testsrc /
   sine into H.264, HEVC, VP9, AV1, Opus, AAC... in MP4/MKV/WebM/TS), so no licence question; baselines made in
   that QEMU environment. FATE samples stay a local/nightly extra, cached.
Order: 1 first (independent, reviewable), 2 for the FFmpeg update, 3 once 1-2 are stable.

## Tickets to cover in the test plan

- Haiku #12963 https://dev.haiku-os.org/ticket/12963 (added 2026-12-10, user request). Not read yet:
  dev.haiku-os.org blocks automated fetches (Anubis bot check), so read it in a browser. Then turn its
  reproduction into a case in the plan: a layer 1 round-trip test if it can be generated, otherwise a
  corpus file plus a mediatest/MediaPlayer step (layers 2/E). Check whether RenkuOS still shows it and
  whether Haiku has fixed it.
