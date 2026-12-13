Title: BColorControl: check what the archive constructor reads
Branch: colorcontrol-archive-layout

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

The archive constructor of BColorControl had four problems:

- It read `_layout`, `_csize` and `_use_off` into uninitialized variables and took any `_layout`. `_InitData()` divides by the number of columns of the layout, so layout 0 (or a missing field that happened to be 0) was a division by zero. Now the variables have the defaults of the other constructors and only the five `color_control_layout` values are accepted.
- It cast whatever views were named `_red`, `_green` and `_blue` to `BTextControl*` and made no new ones when they were missing, so `_InitData()` crashed on NULL or used another kind of view. Now it checks them with `dynamic_cast` and makes new text fields, as the other constructors do, when any is missing, of another kind, or without a text view (left so when unarchiving a managed archive fails before its `AllUnarchived()`). It looks only among its own children: `FindView()` also finds the fields of a nested color control, which the outer one would use, or remove and delete.
- The value was set before the text fields existed; it is set after them now.
- It took any cell size, which sets the size of the control; the color ramps are drawn with a line per pixel, so a fuzzed cell size of 786432 made drawing take forever (on main it crashed in `BView::AddLine()`). Now an archived cell size that is not positive or is above 256 becomes the default, 8. `SetCellSize()` is not changed.

The `B_SCREEN_CHANGED` rebuild, which calls `_InitData()` with an archive of the control, finds valid text fields and behaves as before.

Haiku master has the same code.

## Revert plan

Revert the three commits. Nothing depends on them. Bad archives then crash the receiving team again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 1 (an archive with only `class`): before, `Divide error`; after, PASS (instantiated, drawn, deleted).
- `archtest` 2 (a real archive with `_layout` 0 and `_red` replaced by a BStringView): before, `Divide error`; after, PASS.
- A fuzzed managed archive whose text controls were half made: before the second commit, a crash in `BTextView::SetAlignment()` from `_InitData()`; after, no crash.
- A real deep archive (`Archive(&a, true)`): the archived `_red`/`_green`/`_blue` controls are used, with their text views, before and after.
- `archtest` 25 (a real deep archive: value set, archived again) passes before and after.
- `archtest` 37 (a real deep archive with a cell size of 786432, resized to its preferred size and drawn): before, no result in 20 s (killed); after, PASS (516 pixels wide).
- `archtest` 38 (a color control holding another, deep archive without the outer `_red`): before, segment violation; after, PASS.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 1, `Divide error`; 2, `Divide error`; 37, PASS (gcc2), no result in 20 s (x86); 38, segment violation; 25 passes. With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
