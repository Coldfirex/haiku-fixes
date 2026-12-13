Title: BMenuField: fix the menu bar of unarchived menu fields
Branch: menufield-archive-menu

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

Three problems in `BMenuField` when it comes from an archive, one commit each:

- `_InitMenuBar(const BMessage*)` took the view named `_mc_mb_` as the menu bar with a C cast, called `InitObject2()` only for a new menu bar, and then called `_AddMenu()` with the menu bar's submenu for both cases. For an archived menu bar, which already holds its menu, that added the menu a second time: the menu bar had two items for the same menu, and deleting the field freed the menu twice (`debugger()`: "double free"). Every `BMenuField` unarchived from a deep archive did this, an archive of only `class` too. Now the archived menu bar is checked with `dynamic_cast`, gets the mouse filter `InitObject2()` would add, and its menu is taken as it is; a new menu bar gets a new menu as before.
- For a managed archive, `AllUnarchived()` returned before `_InitMenuBar()` when `BView::AllUnarchived()` failed, which left `fMenuBar` NULL, and the field crashed in `AllAttached()` when added to a window. `instantiate_object()` returns the field anyway. Now the menu bar is set up first and the error is returned after.
- When unarchiving fails elsewhere in the archive, the unarchiver does not call `AllUnarchived()` at all for the objects it has not reached yet, and a menu field that is a child of another view in such an archive is kept without a menu bar. Now the archive constructor makes a menu bar for managed archives too, as it does for old style archives, and `AllUnarchived()` removes it with its menu before the archived one is looked up.  `_InitMenuBar()` now looks for the menu bar among the field's own children only: `FindView()` searches all descendants, so a menu field nested in another would take the inner field's placeholder, which the inner field then deletes. `BSplitView` gets its layout the same way.

Haiku master has the same code.

## Revert plan

Revert the three commits. Nothing depends on them. Unarchived menu fields then hold their menu twice again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5 (main has not changed the Interface Kit or the archive code since; the branch merges cleanly with main 466de7735f), alone, with this change and with all 22 archive changes, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 3 (an archive with only `class`): before, `debugger()` "bogus pointer (double free?)" on delete; after, PASS.
- `archtest` 4 (a real deep archive of a field with a two-item pop-up menu): before, two items in the menu bar and "double free" on delete; after, one item, attached to a window, deleted.
- Three fuzzed managed archives whose `BView::AllUnarchived()` failed (a bad child token, a child of an unknown class): before the second commit, crashes in `AllAttached()` and `BWindow::AddChild()`; after, no crash.
- `archtest` 18 (a BMenuField child of a view whose `AllUnarchived()` fails): before, segment violation; after, PASS.
- `archtest` 27 (a BMenuField holding a BMenuField, deep archive without the outer menu bar): before, `debugger()` "double free"; after, PASS.
- Fuzzer with all 22 archive changes: campaign 5, 100,000 mutated archives per seed: seeds 91-98 with the first 21 changes, 98-100, 111 and 121-128 with the final BSlider change, and 127 and 141-147 with all 22. It found two stops that this set now fixes: BSlider hash marks with a huge archived frame (seed 98) and layout weights that are not numbers (seed 127). Seed 143 found a double free of a tab view's page view claimed by two objects of the archive; main has it too, and it is not fixed here. Seeds 92 and 111 and two guarded-heap runs were stopped by the 10 second watchdog while waiting for the app_server (another fuzzing run was drawing on the same desktop); their inputs replay clean. Three guarded-heap runs (20,000 archives each) stopped at a 96 GiB allocation from a fuzzed nested message, which the normal heap refuses (`B_NO_MEMORY`); three ran clean. All 100 inputs saved from earlier campaigns (crashes and stops on main) replay without a crash.


32BIT-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
