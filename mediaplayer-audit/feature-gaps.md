# MediaPlayer: missing features compared with VLC / mpv (saved 2026-12-14, user request)

Found by reading the MediaPlayer source (src/apps/mediaplayer). Not checked yet against open/merged
RenkuOS PRs or upstream Haiku: do that first (see check-renkuos-prs-before-fixing), then rank.

Already there: audio/video/subtitle track menus, aspect ratio, external SRT subtitles, loop, resume,
playlist shuffle, open network URL.

Missing:
- Subtitles: embedded subtitle streams, ASS/SSA styling, image subtitles (DVD/PGS), subtitle delay.
- Audio delay (A/V sync offset).
- Playback speed control in the UI (the rate plumbing already exists; likely the easiest item).
- Hardware video decoding (CPU only today; hurts high-res HEVC/AV1).
- Video filters: deinterlace, sharpen, rotate, brightness/contrast.
- Audio: equalizer, volume normalization.
- Navigation: chapters, DVD menus, jump-to-time box, A-B loop.
- Snapshot (save the current frame).
- Streaming: HLS/DASH, casting.
- Media library (files and playlists only today).

Likely most user-visible: hardware decoding and speed control.
