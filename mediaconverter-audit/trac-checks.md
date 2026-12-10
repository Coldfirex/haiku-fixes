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
