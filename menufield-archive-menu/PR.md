Title: BMenuField: add the menu once when unarchiving
Branch: menufield-archive-menu

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

Two problems in `BMenuField` when it comes from an archive:

- `_InitMenuBar(const BMessage*)` took the view named `_mc_mb_` as the menu bar with a C cast, called `InitObject2()` only for a new menu bar, and then called `_AddMenu()` with the menu bar's submenu for both cases. For an archived menu bar, which already holds its menu, that added the menu a second time: the menu bar had two items for the same menu, and deleting the field freed the menu twice (`debugger()`: "double free"). Every `BMenuField` unarchived from a deep archive did this, an archive of only `class` too. Now the archived menu bar is checked with `dynamic_cast`, gets the mouse filter `InitObject2()` would add, and its menu is taken as it is; a new menu bar gets a new menu as before.
- For a managed archive, `AllUnarchived()` returned before `_InitMenuBar()` when `BView::AllUnarchived()` failed, which left `fMenuBar` NULL, and the field crashed in `AllAttached()` when added to a window. `instantiate_object()` returns the field anyway. Now the menu bar is set up first and the error is returned after.

Haiku master has the same code.

## Revert plan

Revert the two commits. Nothing depends on them. Unarchived menu fields then hold their menu twice again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5, alone and with this change, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), nightly hrev60072 (2027-18).
- `archtest` 3 (an archive with only `class`): before, `debugger()` "bogus pointer (double free?)" on delete; after, PASS.
- `archtest` 4 (a real deep archive of a field with a two-item pop-up menu): before, two items in the menu bar and "double free" on delete; after, one item, attached to a window, deleted.
- Three fuzzed managed archives whose `BView::AllUnarchived()` failed (a bad child token, a child of an unknown class): before the second commit, crashes in `AllAttached()` and `BWindow::AddChild()`; after, no crash.
- Fuzzer with all twelve archive changes: CAMPAIGN-TBD

**32-bit**, QEMU VM, nightly 2027-1 x86_gcc2 hybrid: `libbe.so` for x86_gcc2 (gcc2) and x86 (gcc 15) built from main and from main with all twelve archive changes; `archtest` built with each compiler. Cases 3 and 4: double free before, PASS after, on both.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
