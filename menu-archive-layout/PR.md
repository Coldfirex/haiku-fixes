Title: BMenu: check the layout and the items an archive gives
Branch: menu-archive-layout

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

The archive constructor of `BMenu` took any `_layout` value, and for a matrix menu added each item that has no frame in `_i_frames` with `AddItem(BMenuItem*)`, which calls `debugger()` for matrix menus ("this method can only be called if the menu layout is not B_ITEMS_IN_MATRIX"). So an archive sent to a shelf stopped the team. A real archive has a frame for every item of a matrix menu.

Now only the three `menu_layout` values are taken, an item that a matrix menu cannot place is deleted, and so is an object of the item list that is not a `BMenuItem` (it was leaked).

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Such archives then stop the team again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) with the two menu changes alone, and with all 25 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with fields changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 51 (a real deep archive of a matrix menu with two items, `_i_frames` removed): before, `debugger()` "BMenu::AddItem(BMenuItem*, int32) this method can only be called if the menu layout is not B_ITEMS_IN_MATRIX"; after, PASS (no item added).
- The fuzzed input (campaign 5l seed 185, a `BMenu` archive whose `_layout` was changed to 2, `B_ITEMS_IN_MATRIX`, without frames): with the other archive changes but not this one, the same `debugger()` call; with it, no crash.
- The 108 inputs saved from all fuzzing campaigns replay without a crash with all archive changes; `archtest` 1 to 53 pass with them (55 runs with the guarded heap ones).

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all archive changes. With the changes, `archtest` 1 to 53 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` 51 on main: the same `debugger()` call with both compilers. With the changes, it passes with both.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
