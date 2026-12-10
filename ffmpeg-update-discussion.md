# Media Kit testing before an FFmpeg update: how do we handle it today?

I'd like to update the system FFmpeg from 6.1 to the current release. Before I do, I want to ask how media regressions are caught today, and to propose a way to test the update properly.

## Why I'm asking

Over the last weeks I've sent a series of Media Kit and ffmpeg add-on fixes (#1145–#1168): MediaConverter, planar audio, codec headers, encoder and decoder draining, the chunk cache, audio frame sizes, Vorbis/MP3 encoding and encoder threads. To test them I built a set of scripts and small tools. They write files with every writable format and encoder, decode them back, and measure frame counts, audio level and pitch, and picture quality (PSNR). They run on x86_64, x86_gcc2 and x86, and they drive MediaConverter through scripting.

That covers writing and MediaConverter well. An FFmpeg update mostly changes the other side: probing and demuxing, the decoders, and pixel and sample conversion. For that we have almost nothing:

- Every test input is a synthetic file we wrote ourselves. Nothing decodes H.264, HEVC, VP8/VP9, AV1, Opus, WMA or ALAC, or MP4, WebM, FLV, ASF or MPEG-TS files made by other software. Nothing covers 5.1 or mono audio, 10-bit or 4:2:2 video, B-frames, variable frame rate, cover art or subtitles.
- Seeking is tested only to the start and one middle point.
- Durations, frame counts and timestamps are printed but never checked.
- Nothing tests damaged or truncated files. I hit a crash on one by accident this week.
- MediaPlayer, the main user of the decoders, has no automated test.
- There is no baseline to compare against, so a change in decoded output goes unnoticed unless something crashes.

## How it looks in the tree and CI

As far as I can tell:

- `src/tests/kits/media` builds `libmediatest.so`, a CppUnit library run by `UnitTester` (`jam unittests`). Its seven tests cover format lists, buffers and time codes. None reads, decodes, seeks or writes a file. The other media tests are manual demos.
- CI builds x86_64, x86_gcc2h and arm64 and boots each image in QEMU. `boot-check.sh` watches the serial log for the banner and failure markers. No tests run inside the booted system.

**Questions for the team:**

1. Is there an existing way media changes are tested before merging, or a test setup someone runs that I've missed?
2. Has anyone tested an FFmpeg update before (here or upstream), and what broke?
3. Would the group want tests like the ones below in the tree, and eventually in CI? Who would want to review them?
4. Any objection to updating FFmpeg once the tests below exist? Is there a preferred target version?

## What I propose

Three layers, each usable on its own:

1. **Round-trip unit tests in `libmediatest.so`.** Write a file with each writable format and encoder, read it back, and check frame counts, durations, quality thresholds, seeking, end of stream and codec headers. No downloaded media and the same results every run. They must build with gcc2. They would go in as small separate PRs and give later media PRs a named test to cite (REVIEW.md §3, "smoke pass + relevant stress run").
2. **A comparison tool, `mediatest`, for the FFmpeg update.** It decodes every file of a test collection and records as text the formats, frame counts, durations, metadata, a checksum for every decoded frame and audio buffer, timestamps, and the results of seeking to fixed positions. It is run once on FFmpeg 6.1 as the baseline and again after the update, and it lists every difference. Each architecture gets its own baseline. Decoders that give bit-identical output are compared exactly. Floating-point audio decoders and color conversion get tolerances (PSNR, maximum error). The collection would be about 100–150 files from FFmpeg's FATE test media plus generated files, fetched by a script with a checksum list and not committed, since the samples have mixed licences. A pass over truncated and corrupted copies of every file would catch crashes and hangs.
3. **Later, a CI job.** This would be nightly or manual at first, not part of the PR gate. A boot script in a test image runs the unit tests and `mediatest` and writes "MEDIATEST PASS", or the failures, to the serial log. `boot-check.sh`'s REQUIRE setting already supports waiting for a line like that. The CI media would be short clips generated on the Linux runner with its own ffmpeg (H.264, HEVC, VP9, AV1, Opus and AAC in MP4, MKV, WebM and TS), which avoids the licence question. QEMU without hardware acceleration is slow, so the clips have to stay short, and the baselines have to be made in that same QEMU setup.

The order would be 1 first, then 2, then the FFmpeg update itself. 3 would come once 1 and 2 have proven stable.

Feedback welcome, especially on question 3 and on what you'd want checked that isn't listed here.

Assisted-by: Claude Opus 5.5
