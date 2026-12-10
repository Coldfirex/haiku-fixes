# Trac #9616 and #14330 against the MediaConverter / Media Kit PRs (2026-12-10)

Machine: VM 108 (x86_64), base 398eb80047. "Stock" = system MediaConverter + system ffmpeg add-on.
"Patched" = MediaConverter_all (#1145-#1151) + libmedia/add-on build-fs2 (#1153 #1154 #1156 #1157 #1160).
Tool: mc14330.sh (one MediaConverter session, several conversions of one input, format changed in between,
every output probed). Results: results/x86_64/trac14330-{b..g}.txt.

## #14330 "Mediaconverter: sometimes creates two tracks" (Kits/Media Kit, 2018, no comments since)

Not reproduced, stock or patched.
- Stock, video only: mkv -> avi -> mpg -> mkv in one session: every file 1 track.
- Stock, FLAC + MPEG-4: avi 2 tracks.
- Patched, AC-3 + MPEG-4: mkv, avi, mkv, mpg, avi, (ogv fails: no MPEG-4 in Ogg), mkv: every file exactly 2 tracks.
- Patched, FLAC + MPEG-4: avi, (wav fails), mkv, (ogg fails): every written file 2 tracks.
- The code can't make a second track of one kind: _ConvertFile creates at most one audio and one video track
  (extra input tracks only set multiTrack). BMediaFile::CreateTrack/MediaWriter::CreateEncoder add one stream each.
- Looks like it at first: a failed file stays in the list (srcIndex++), so the next Convert converts it again
  as well and writes "name 1.ext" too - two files, not two tracks. Expected behaviour.
- BeScreenCapture part not tested (not installed).
Suggest: comment on the ticket with the test, ask the reporter for a sample; close as not reproducible if none.

## #9616 "MediaConverter doesn't convert to OGG or MP3 and converts to WAV with video" (enhancement, open)

Comment 33 (2014) fixed the crashes, truncation and sample formats; left open for "no Vorbis or MP3 output".
State now:
- Vorbis / MP3 output: still not offered. The system libavcodec.so.60 (ffmpeg6) links libvorbis(enc), libmp3lame,
  libopus and has the encoders libvorbis, libmp3lame, libopus, mp2fixed; EncoderTable.cpp has no entry for any.
  With planar input (#1154), codec header (#1156, Vorbis/Opus need it in Ogg/Matroska) and drain (#1157), adding
  entries looks feasible. Not tried yet.
- "WAV with video": now fails instead (FFmpeg: "WAVE files have exactly one stream"), stock and patched; same for
  "Ogg Audio" ("Unsupported codec id in stream 0"). MediaConverter offers video codecs for audio-only formats:
  get_next_encoder() filters by family only. WAV's muxer entry already lacks B_KNOWS_ENCODED_VIDEO; "Ogg Audio"
  (audio/ogg) wrongly claims it. Fix: get_next_encoder() skips encoders whose kind the file format doesn't know
  (helps every app), plus drop B_KNOWS_ENCODED_VIDEO from audio/ogg in MuxerTable.cpp.
- Comment 34 "Matroska files not playable on Mac/Windows": FLAC/AAC in Matroska had no CodecPrivate; fixed by
  #1156 (Haiku reads them back; not checked with another OS's player).
- Truncated end (comments 7/16/31): fixed by hrev48552; remaining short last frames fixed by #1157/#1159.

# Trac #11657 "MediaConverter could use more CPU cores" (2026-12-10)

Machine: laptop (i7-7700HQ, 4 cores / 8 threads), stock system (main of Dec 8 2026). Tools: mccpu.cpp (samples a
team's per-thread CPU time each second), mcgen MCGEN_SIZE, lap11657.sh / lap11657b.sh. Results:
results/laptop-11657.txt. Input: 30 s 1280x720 MPEG-4 Matroska, video only (the stock add-on can't encode mcgen's
16-bit audio, #1153).

Still applies.
- Encoding alone (mcgen, 30 s 720p MPEG-4): 4.0 s, 1.00 CPUs for the whole run, all in the one writing thread.
- MediaConverter, 1 file (720p MPEG-4 -> Matroska MPEG-4): 5 s, 1.05 CPUs average, peak 1.33. The converter
  thread (decode hand-off, color conversion, encode) runs at ~95% of one CPU; the 8 decoder frame threads
  (av:mpeg4:df0-7) use ~3% each.
- MediaConverter, batch of 4 such files: 20 s (4x one file), 1.10 CPUs average: files run one after another.
- Potential: 1 encode 4.6 s, 4 encodes in parallel 5.4 s -> ~3.4x throughput on this machine.
Why:
- AVCodecEncoder never sets AVCodecContext::thread_count; FFmpeg's default is 1 (options_table.h "threads" = 1;
  only the ffmpeg CLI asks for "auto"). The decoder sets thread_count = cpu_count (since 2024).
  #11212 ("Video encoding is single-threaded") was closed in 2018 as "FFmpeg does this already" - not true for
  the library defaults. Encoders that can thread: MPEG-4, MPEG-1/2 (slices), MJPEG, DV (frames + slices);
  libtheora, AC-3, AAC, FLAC, libvorbis, libmp3lame don't.
- MediaConverter converts one file at a time on one "converter thread".
Options: (a) encoder thread_count = cpu_count + thread_type (helps every app, video only; slice threading
 changes the bitstream - #11212 comment 9 reported distorted output with the old FFmpeg 0.10; needs checking);
 (b) MediaConverter converts several files in parallel (any codec, MediaConverter only; UI/progress changes).
Side finding: mcprobe (test tool) crashed twice decoding a stock-written file whose AC-3 track had failed
 ("Initialization failed" at the first write, track still in the file); report on the laptop Desktop (no stack).
 Not investigated (tool or decoder).
