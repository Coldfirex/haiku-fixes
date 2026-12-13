Title: BMenuField: fix the menu bar of unarchived menu fields
Branch: menufield-archive-menu

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

Three problems in `BMenuField` when it comes from an archive, one commit each:

- `_InitMenuBar(const BMessage*)` took the view named `_mc_mb_` as the menu bar with a C cast, called `InitObject2()` only for a new menu bar, and then called `_AddMenu()` with the menu bar's submenu for both cases. For an archived menu bar, which already holds its menu, that added the menu a second time: the menu bar had two items for the same menu, and deleting the field freed the menu twice (`debugger()`: "double free"). Every `BMenuField` unarchived from a deep archive did this, an archive of only `class` too. Now the archived menu bar is checked with `dynamic_cast`, gets the mouse filter `InitObject2()` would add, and its menu is taken as it is; a new menu bar gets a new menu as before.
- For a managed archive, `AllUnarchived()` returned before `_InitMenuBar()` when `BView::AllUnarchived()` failed, which left `fMenuBar` NULL, and the field crashed in `AllAttached()` when added to a window. `instantiate_object()` returns the field anyway. Now the menu bar is set up first and the error is returned after.
- When unarchiving fails elsewhere in the archive, the unarchiver does not call `AllUnarchived()` at all for the objects it has not reached yet, and a menu field that is a child of another view in such an archive is kept without a menu bar. Now the archive constructor makes a menu bar for managed archives too, as it does for old style archives, and `AllUnarchived()` removes it with its menu before the archived one is looked up.  `_InitMenuBar()` now looks for the menu bar among the field's own children only: `FindView()` searches all descendants, so a menu field nested in another would take the inner field's placeholder, which the inner field then deletes. `BSplitView` gets its layout the same way.

Haiku master has the same code.

## Revert plan

Revert the three commits. Nothing depends on them. Unarchived menu fields then hold their menu twice again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 3 (an archive with only `class`): before, `debugger()` "bogus pointer (double free?)" on delete; after, PASS.
- `archtest` 4 (a real deep archive of a field with a two-item pop-up menu): before, two items in the menu bar and "double free" on delete; after, one item, attached to a window, deleted.
- Three fuzzed managed archives whose `BView::AllUnarchived()` failed (a bad child token, a child of an unknown class): before the second commit, crashes in `AllAttached()` and `BWindow::AddChild()`; after, no crash.
- `archtest` 18 (a BMenuField child of a view whose `AllUnarchived()` fails): before, segment violation; after, PASS.
- `archtest` 27 (a BMenuField holding a BMenuField, deep archive without the outer menu bar): before, `debugger()` "double free"; after, PASS.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 3, `debugger()` "bogus pointer (double free?)"; 4, `debugger()` "double free"; 18, segment violation; 27, `debugger()` "double free". With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
