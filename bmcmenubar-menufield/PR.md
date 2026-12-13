Title: _BMCMenuBar_: work without a menu field as parent
Branch: bmcmenubar-menufield

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

`_BMCMenuBar_`, the menu bar of a `BMenuField`, took its parent as the menu field with a `static_cast` in `AttachedToWindow()`, and `Draw()`, `FrameResized()` and `SetEnabled()` used it. The class has an `Instantiate()`, so an archive can make one alone, which a shelf then attaches: with no parent it crashed in `Draw()` (in `BMenuField::_MenuBarWidth()` on NULL), and under another kind of view it used that view as a `BMenuField`.

Now `AttachedToWindow()` uses a `dynamic_cast`, and the three methods skip the menu field work when there is none. `BMenuField` already uses `dynamic_cast` for its menu bar.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Such menu bars then crash again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- Four fuzzed archives of `_BMCMenuBar_` alone: before, crashes in `BMenuField::_MenuBarWidth()` from `_BMCMenuBar_::Draw()` (address 0x60); after, no crash.
- `archtest` 4 and 5 (real menu fields, whose menu bar has the field as parent) pass with this change.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- The fuzzed inputs were run on x86_64 only.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
