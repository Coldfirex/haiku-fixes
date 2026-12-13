Title: BTextToolTip: make the text view when unarchiving
Branch: texttooltip-archive

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

The archive constructor of `BTextToolTip` was empty: it did not call the archive constructor of `BToolTip`, and left `fTextView` uninitialized. `View()`, `Text()`, `SetText()` and the destructor use it, so a text tool tip made by `instantiate_object()` crashed when it was used or deleted: the destructor deleted a garbage pointer. The fuzzer found it through a menu archive whose item list held a `BTextToolTip`, with a change that deleted such objects (since taken out of the menu PR).

Now it calls the archive constructor of `BToolTip` (which reads `sticky`) and makes the text view. `Archive()` does not add the text yet (a TODO in the code), so the view starts empty; this PR does not change the archive format.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Unarchived text tool tips then crash again when used or deleted.

## How this was tested

`libbe.so` built from main f3139561f5 (the code changed here is unchanged up to main 466de7735f) with the four menu, tool tip and UTF-8 changes alone, and with all 27 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with fields changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 54 (an archive with only `class` = `BTextToolTip`: `View()`, `SetText()`, `Text()`, then the last reference released): before, segment violation; after, PASS.
- The fuzzed input (campaign 6 seed 229) crashed in `~BTextToolTip()` with an earlier version of the menu PR that deleted such objects; `archtest` 54 shows the same bug without it.
- The 115 inputs saved from all fuzzing campaigns replay without a crash with all archive changes; `archtest` 1 to 55 pass with them (58 runs with the guarded heap ones).

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all archive changes. With the changes, `archtest` 1 to 55 pass with both compilers (15, 16 and 55 also under the guarded heap).
- `archtest` 54 on main: segment violation with both compilers. With the changes, it passes with both.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
