Title: BMenu: check that the window is a menu window
Branch: menu-window-cast

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

`BMenu::_UpdateWindowViewSize()`, called when a menu is attached to a window and when its items change, and `BMenu::_Track()` took the menu's window as a `BMenuWindow` with a `static_cast`. A `BMenu` can be archived, so a shelf can instantiate one and add it to its own window; the menu then used that window as a menu window, reading past the end of the `BWindow` object, and `BMenuWindow::DetachScrollers()` could remove and delete views from the pointers it found there.

Now both use `dynamic_cast`, as the other places in `Menu.cpp` already do. A menu outside a menu window is not resized with its window and does not scroll, as a menu without a window already did. In the tree, only `BMenuWindow` holds menus.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Menus in ordinary windows then read past the window again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5 (main has not changed the Interface Kit or the archive code since; the branch merges cleanly with main 466de7735f), alone, with this change and with all 22 archive changes, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 15 (a BMenu with items, deep archive, added to an ordinary window) under the guarded heap: before, general protection fault; after, PASS. Without the guarded heap it passes before too.
- Fuzzer with all 22 archive changes: campaign 5, seeds 91-98 and (with the final BSlider change) 98-100 and 111, 100,000 mutated archives each: seed 98 found the BSlider stop fixed in slider-hashmark-count, and nothing else crashed or called `debugger()` in libbe. Seeds 92 and 111 and two runs under the guarded heap were stopped by the 10 second watchdog while waiting for the app_server (another fuzzing run was drawing on the same desktop); their inputs replay clean. Two guarded-heap runs stopped at a 96 GiB allocation from a fuzzed nested message, which the normal heap refuses (`B_NO_MEMORY`). All 97 inputs saved from earlier campaigns (crashes and stops on main) replay without a crash.

32BIT-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
