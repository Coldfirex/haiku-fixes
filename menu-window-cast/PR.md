Title: BMenu: check that the window is a menu window
Branch: menu-window-cast

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

`BMenu::_UpdateWindowViewSize()`, called when a menu is attached to a window and when its items change, and `BMenu::_Track()` took the menu's window as a `BMenuWindow` with a `static_cast`. A `BMenu` can be archived, so a shelf can instantiate one and add it to its own window; the menu then used that window as a menu window, reading past the end of the `BWindow` object, and `BMenuWindow::DetachScrollers()` could remove and delete views from the pointers it found there.

Now both use `dynamic_cast`, as the other places in `Menu.cpp` already do. A menu outside a menu window is not resized with its window and does not scroll, as a menu without a window already did. In the tree, only `BMenuWindow` holds menus.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Menus in ordinary windows then read past the window again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 15 (a BMenu with items, deep archive, added to an ordinary window) under the guarded heap: before, general protection fault; after, PASS. Without the guarded heap it passes before too.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 15 under the guarded heap, guard page access (gcc2), `debugger()` "didn't find area for address" (x86); 15 passes. With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
