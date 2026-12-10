# ffmpeg: encode video with slice threads on all CPUs

Video encoding used one CPU. `AVCodecEncoder` never set a thread count, so FFmpeg ran on one thread, which is its library default; only FFmpeg's command-line tool asks for "auto". The decoder has used all CPUs since 2024. On an 8-thread laptop, a MediaConverter conversion used about one CPU.

This is part of Haiku Trac #11657, "MediaConverter could use more CPU cores". #11212, "Video encoding is single-threaded", was closed on the assumption that FFmpeg already did this by itself.

This PR sets the thread count to the CPU count for video, with slice threading. MPEG-1, MPEG-2, MPEG-4, MJPEG and DV then split each frame into slices that are encoded in parallel.
- Frame threading is left off. It holds frames back, and video encoders are not drained at the end of the stream, so the last frames would be lost.
- FFmpeg itself caps the slice count (at most 32, and no more than the frame has macroblock rows), so machines with many cores are fine.
- Theora (libtheora) and the audio encoders don't support threads and are unchanged.

Independent of the other open Media Kit PRs.

The gain is about 1.3–1.5×, not a multiple of the core count. The RGB→YUV color conversion still runs in the calling thread, and so does the rest of the application's own work. Converting several files at once in MediaConverter would be a separate change.

## Revert plan

Revert this commit. Nothing depends on it. Video encoding will use one thread again.

## How this was tested

Built the ffmpeg add-on for x86_64, x86_gcc2 and x86, with no new warnings. The add-ons were installed as test add-ons and removed afterwards.

**Laptop** (i7-7700HQ, 8 threads), 300 frames of synthetic video written to Matroska, once with the stock add-on and once with this PR. Quality is measured as PSNR of every decoded frame against the frames that were encoded.

| Encoder | Stock | This PR | CPUs used | Size | PSNR |
|---|---|---|---|---|---|
| MPEG-4, 1280×720 | 1.90 s | 1.51 s | 1.0 → 1.7 | +0.3% | 32.82 dB, same |
| MPEG-1, 1280×720 | 2.73 s | 1.81 s | 1.0 → 2.2 | +0.6% | same |
| MPEG-2, 1280×720 | 2.55 s | 1.80 s | 1.0 → 2.1 | +3.9% | same (±0.01 dB) |
| MJPEG, 1280×720 | 2.72 s | 1.86 s | 1.0 → 1.8 | +11.6% | same |
| DV, 720×576 | 0.99 s | 0.72 s | 1.0 → 1.8 | same | same |

- The frame counts are the same in every file.
- MJPEG grows the most, because each slice is coded on its own.

**MediaConverter** on the laptop, converting 30 s of 1280×720 MPEG-4 to Matroska MPEG-4:
- 5 s → 4 s, and 1.06 → 1.64 CPUs.
- The converter thread's own time went from 3.8 s to 2.2 s, and the slice threads took about 0.4 s each.
- Same frame count, same PSNR.

**32-bit**, x86_gcc2 and x86, with MPEG-4, MPEG-2 and MJPEG: the same frame counts and PSNR as the stock add-on.

**Suite.** The MediaConverter test suite gives the same statuses and frame counts. The MPEG-4 output files are about 0.9% larger.

Assisted-by: Claude Opus 5.5
