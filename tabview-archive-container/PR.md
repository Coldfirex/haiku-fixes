Title: BTabView: fix unarchiving of tab views
Branch: tabview-archive-container

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

Five problems in unarchiving a `BTabView`, one commit each:

- For a managed archive, the archive constructor leaves `fContainerView` NULL and `AllUnarchived()` sets it, but only after `BView::AllUnarchived()` succeeded. `instantiate_object()` returns the tab view anyway, and most methods use the container view (a crash in `MinSize()`). Now the container view is set up first and the error is returned after.
- Each tab's view is taken without the unarchiver handing over ownership (the selected tab's view is also a child of the container, which owns it) and given to the tab, which deletes it. When unarchiving failed after that, the unarchiver deleted the views of the other tabs as unowned, and deleting the tab view freed them again (`debugger()`: "double free"). Now the unarchiver is told that the tab owns its view.
- When unarchiving fails elsewhere in the archive, the unarchiver does not call `AllUnarchived()` at all for the objects it has not reached yet, and a tab view that is a child of another view in such an archive is kept without a container view. Now the archive constructor makes a container view for managed archives too, as it does for old style archives, and `AllUnarchived()` removes it, with the layout made for it, before the archived ones are taken. `BSplitView` gets its layout the same way.
- `AddTab()` tells a tab which tab view it is in, but `AllUnarchived()` did not, so `BTab::SetEnabled()` on a tab of an unarchived tab view called `Invalidate()` on NULL. This happens with real archives too. Now `AllUnarchived()` sets it.
- The archive can name the tab view itself or a view above it as a tab's view: selecting the tab adds it to the container, the views form a loop and the team hangs. It can also name a child of another view, the same view for two tabs, or the same tab twice or in two tab views, which are then deleted twice. Now `AllUnarchived()` accepts only a tab that is in no tab view yet, and a view that has no parent yet or is in the container view, as in a real archive, and that no other tab has; else unarchiving fails with `B_BAD_DATA`.

Haiku master has the same code.

## Revert plan

Revert the five commits (each can be reverted alone, newest first). Nothing depends on them. Such tab views then crash or hang again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5 (main has not changed the Interface Kit or the archive code since; the branch merges cleanly with main 466de7735f), alone, with this change and with all 22 archive changes, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- A fuzzed archive of a tab view whose `BView::AllUnarchived()` failed: before, a crash in `BTabView::MinSize()` (NULL); after the first commit, no crash.
- A fuzzed archive with two tabs that fails after the first: with the first commit only, `debugger()` "double free" in `~BTab()` from `~BTabView()`; with both, no crash.
- `archtest` 12 (a real deep archive with the layout token out of range) passes before and after; it does not reach these paths.
- `archtest` 19 (a BTabView child of a view whose `AllUnarchived()` fails): before, segment violation; after, PASS.
- `archtest` 20 (a deep archive naming the tab view as its tab's view): before, `debugger()` "AddChild failed - the view already has a parent."; after, PASS (refused).
- `archtest` 23 (two tabs, the first named twice): before, `debugger()` "double free"; after, PASS.
- `archtest` 24 (a real deep archive, a tab disabled after unarchiving): before, segment violation; after, PASS.
- Fuzzer with all 22 archive changes: campaign 5, 100,000 mutated archives per seed: seeds 91-98 with the first 21 changes, 98-100, 111 and 121-128 with the final BSlider change, and 127 and 141-147 with all 22. It found two stops that this set now fixes: BSlider hash marks with a huge archived frame (seed 98) and layout weights that are not numbers (seed 127). Seed 143 found a double free of a tab view's page view claimed by two objects of the archive; main has it too, and it is not fixed here. Seeds 92 and 111 and two guarded-heap runs were stopped by the 10 second watchdog while waiting for the app_server (another fuzzing run was drawing on the same desktop); their inputs replay clean. Three guarded-heap runs (20,000 archives each) stopped at a 96 GiB allocation from a fuzzed nested message, which the normal heap refuses (`B_NO_MEMORY`); three ran clean. All 100 inputs saved from earlier campaigns (crashes and stops on main) replay without a crash.


32BIT-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
