Title: BMenuItem: work without a label
Branch: menuitem-no-label

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

A menu item can have no label: `BMenuItem(NULL, ...)` makes one, and so does an archive without `_label`, or one whose submenu has no name. Most of `BMenuItem` and `BMenu` check for that, but two places did not, and crashed on NULL:

- `DrawContent()` called `strlen()` on the label when the label had to be truncated: when the menu is narrower than its padding, or its width is not a number (a fuzzed menu bar archive with a frame starting at -inf).
- `SetTrigger()` called `strchr()` on it. The archive constructor calls `SetTrigger()` for `_user_trig`.

Now an item without a label draws nothing and has no trigger.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Such items then crash the team again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) with the four menu, tool tip and UTF-8 changes alone, and with all 27 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with fields changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 52 (an archive of a `BMenuItem` with only `class` and `_user_trig`, added to a menu bar that is drawn): before, segment violation (`strchr()` in `SetTrigger()`); after, PASS.
- `archtest` 53 (a real deep archive of a menu bar whose item lost `_label`, drawn 2 pixels wide): before, segment violation (`strlen()` in `DrawContent()`); after, PASS.
- The fuzzed input (campaign 5l seed 204, a menu bar with a frame from -inf whose item has a submenu without a name): with the other archive changes but not this one, segment violation in `strlen()` from `BMenuItem::Draw()`; with it, no crash.
- The 115 inputs saved from all fuzzing campaigns replay without a crash with all archive changes; `archtest` 1 to 55 pass with them (58 runs with the guarded heap ones).

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all archive changes. With the changes, `archtest` 1 to 55 pass with both compilers (15, 16 and 55 also under the guarded heap).
- `archtest` 52 and 53 on main: segment violation with both compilers. With the changes, both pass with both.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
