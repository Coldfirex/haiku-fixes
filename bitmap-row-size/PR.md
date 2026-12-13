Title: BBitmap: refuse a row length whose bitmap size does not fit in int32
Branch: bitmap-row-size

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

`BBitmap::_InitObject()` computes the size of the bits as `bytesPerRow` times the height, in `int32`. A row length larger than the width needs is allowed (only a smaller one is refused), so a large one made the size wrap around: the bitmap got less memory than its rows need, and clearing it (`B_BITMAP_CLEAR_TO_WHITE`), reading it or drawing into it ran past its memory. The app_server refuses such bitmaps since 0e59d6f4c1 (#948), but `B_BITMAP_NO_SERVER_LINK` bitmaps are allocated in the client, from the wrapped size, and an app_server from before #948 still allocated them. Two fuzzed `BBitmap` archives, with a row length of 2^31 - 1 and of about 10^9, crashed the team (with the app_server of a nightly from before #948).

Now `_InitObject()` refuses the bitmap with `B_BAD_VALUE` when its size does not fit in `int32`, the limit the app_server uses. This also applies to `BBitmap(BRect, uint32, color_space, int32 bytesPerRow, ...)`, where an application's row length could wrap the same way.

#891 made the width times height check above it count the last row and column; it does not look at the row length.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Such bitmaps are then made with too little memory again (with the app_server only for `B_BITMAP_NO_SERVER_LINK`).

## How this was tested

All runs use `libbe.so` built from main f3139561f5 (main has not changed the Interface Kit or the archive code since; the branch merges cleanly with main 466de7735f), alone and with all 22 archive changes, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 34 (a BBitmap archive, 16 x 4 B_RGB32, with a row length of 2^31 - 1, the last row written if the bitmap is valid): before, segment violation; after, refused (B_BAD_VALUE).
- `archtest` 35 (the same without the app_server, B_BITMAP_NO_SERVER_LINK, 16 x 3 with a row length of 0x55555560: the size wrapped to 32 bytes): before, segment violation; after, refused.
- Fuzzer with all 22 archive changes: campaign 5, 100,000 mutated archives per seed: seeds 91-98 with the first 21 changes, 98-100, 111 and 121-128 with the final BSlider change, and 127 and 141-147 with all 22. It found two stops that this set now fixes: BSlider hash marks with a huge archived frame (seed 98) and layout weights that are not numbers (seed 127). Seed 143 found a double free of a tab view's page view claimed by two objects of the archive; main has it too, and it is not fixed here. Seeds 92 and 111 and two guarded-heap runs were stopped by the 10 second watchdog while waiting for the app_server (another fuzzing run was drawing on the same desktop); their inputs replay clean. Three guarded-heap runs (20,000 archives each) stopped at a 96 GiB allocation from a fuzzed nested message, which the normal heap refuses (`B_NO_MEMORY`); three ran clean. All 100 inputs saved from earlier campaigns (crashes and stops on main) replay without a crash.


32BIT-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
