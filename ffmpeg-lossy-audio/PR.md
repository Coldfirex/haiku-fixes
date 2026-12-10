# ffmpeg: offer Vorbis and MP3 encoders, and write MP3 files

**Depends on #1160** (this branch is stacked on #1153, #1154, #1156, #1157 and #1160; only the last commit, "ffmpeg: offer Vorbis and MP3 encoders, and write MP3 files", belongs to this PR). Vorbis needs the codec header data from #1156.

The ffmpeg add-on offered no lossy audio encoder for Ogg or MP3. That's the main open part of Haiku Trac #9616, "MediaConverter doesn't convert to OGG or MP3". The system FFmpeg already has libvorbis and libmp3lame, so this PR offers them:
- **Vorbis** for Ogg Audio, Ogg Video and Matroska. FFmpeg's own Vorbis encoder is experimental, so FFmpeg picks libvorbis.
- **MP3** for MPEG, Matroska and the MP3 file format. The MP3 file format was only readable until now and is now writable.

Opus is left out: libopus only accepts 48 kHz and a few lower rates, and the encoder doesn't resample yet.

The disabled (`#if 0`) MP3 and Vorbis entries, which use codec IDs that no longer exist, are removed.

Known limits, all already present for other codecs:
- The MP3 file format lists FLAC, AAC and AC-3 too, because encoders are matched to formats only by family. FFmpeg refuses them at the first write ("Exactly one MP3 audio stream is required"). FLAC in DV or MPEG behaves the same way today.
- AVI isn't offered MP3, because AVI is a different format family.
- When an MP3 file is read back, the encoder delay at the start isn't trimmed. That's a reader-side limitation that applies to all MP3 files.

## Revert plan

Revert this commit. Nothing depends on it. Vorbis and MP3 will no longer be offered, and MP3 files will be read-only again.

## How this was tested

Built the ffmpeg add-on (with libmedia from the stack) for x86_64, x86_gcc2 and x86, with no new warnings.
- The add-ons were installed as test add-ons and removed afterwards.
- The test libmedia was loaded only by the test processes.
- The system FFmpeg on all three architectures includes libvorbis and libmp3lame.

**Encoder lists:**
- Vorbis is listed for Matroska, Ogg Audio and Ogg Video.
- MP3 is listed for Matroska, MPEG and MP3.
- Nothing else changes.

**Writing.** A test program wrote 2 s of a 16-bit stereo 440 Hz sine with each format and encoder pair, then decoded and measured each file:

| File | Size | Decoded |
|---|---|---|
| MP3, MP3 | 32,853 bytes | 2.04 s, 440 Hz |
| Matroska, MP3 | 33,674 bytes | 2.04 s, 440 Hz |
| MPEG, MP3 | 34,816 bytes | 2.04 s, 440 Hz |
| Matroska, Vorbis | 10,373 bytes | 2.01 s, 440 Hz |
| Ogg, Vorbis | 9,494 bytes | 2.01 s, 440 Hz |

- On x86_gcc2 and x86 the files are byte-for-byte the same size and decode identically.
- With video, 10 s each:
  - Matroska with MPEG-4 and Vorbis: 250 video frames and 10 s of audio.
  - MPEG with MPEG-1 and MP3: 249 video frames and 10 s of audio.

**MediaConverter**, converting the 20 s test Matroska file (MPEG-4 video, float audio) with "No video":
- To Ogg Audio with Vorbis: 54,784 bytes, audio only, 20.0 s, 440 Hz.
- To MP3: 561,259 bytes, audio only, 20.0 s, 440 Hz.
- To Matroska with MPEG-4 and Vorbis: 500 video frames and 20 s of audio.

**Suite.** The MediaConverter test suite (15 cases) gives the same results as with #1160.

Assisted-by: Claude Opus 5.5
