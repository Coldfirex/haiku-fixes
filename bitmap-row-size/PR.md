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

TESTS-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
