Title: BBitmap: refuse a row length whose bitmap size does not fit in int32
Branch: bitmap-row-size

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

`BBitmap::_InitObject()` computes the size of the bits as `bytesPerRow` times the height, in `int32`. A row length larger than the width needs is allowed (only a smaller one is refused), so a large one made the size wrap around: the bitmap got less memory than its rows need, and clearing it (`B_BITMAP_CLEAR_TO_WHITE`), reading it or drawing into it ran past its memory. The app_server refuses such bitmaps since 0e59d6f4c1 (#948), but `B_BITMAP_NO_SERVER_LINK` bitmaps are allocated in the client, from the wrapped size, and an app_server from before #948 still allocated them. Two fuzzed `BBitmap` archives, with a row length of 2^31 - 1 and of about 10^9, crashed the team (with the app_server of a nightly from before #948).

Now `_InitObject()` refuses the bitmap with `B_BAD_VALUE` when its size does not fit in `int32`, the limit the app_server uses. This also applies to `BBitmap(BRect, uint32, color_space, int32 bytesPerRow, ...)`, where an application's row length could wrap the same way.

#891 made the width times height check above it count the last row and column; it does not look at the row length.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Such bitmaps are then made with too little memory again (with the app_server only for `B_BITMAP_NO_SERVER_LINK`).

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 34 (a BBitmap archive, 16 x 4 B_RGB32, with a row length of 2^31 - 1, the last row written if the bitmap is valid): before, segment violation; after, refused (B_BAD_VALUE).
- `archtest` 35 (the same without the app_server, B_BITMAP_NO_SERVER_LINK, 16 x 3 with a row length of 0x55555560: the size wrapped to 32 bytes): before, segment violation; after, refused.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 34, segment violation; 35, segment violation. With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
