Title: BView: delete the layout items of a view that has no parent
Branch: view-delete-layout-items

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

A view's layout items point to it, and the view keeps a list of them. `~BView()` removes those items from their layouts and deletes them, but only if the view has a parent with a layout (`_RemoveLayoutItemsFromLayout()` returns early otherwise). Items of any other view stay in their layouts, pointing to freed memory, and the next layout of them uses it.

`BLayout::AddItem()` makes an item's view a child of the layout's target, so the API does not get there, but archives do. A fuzzed `BSplitView` archive whose child list (`_views`) is missing named its two views only through the split layout's items. Unarchiving the layout failed (one item weight for two items), so the unarchive manager deleted the objects nobody had adopted, among them the two views, while the layout kept the item for the first one. Sizing the split view then called through the freed view. A `BGroupView` archive whose layout names a missing item does the same.

Now a view that is deleted always removes and deletes its layout items. `RemoveSelf()` is not changed: a view that is only removed from its parent keeps its items where the parent has no layout, as before. Layout code never deletes views (only items), so removing items from the destructor cannot re-enter a layout that is walking its items; the order in the destructor (children, then the view's own layout, then its items) is the one from e837ee8bc6 and is unchanged.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Such archives then crash again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5 (main has not changed the Interface Kit or the archive code since; the branch merges cleanly with main 466de7735f), alone and with all 22 archive changes, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 30 (a BSplitView deep archive without its child list and with one item weight for two items: the layout fails and the views are deleted): before, segment violation; after, PASS.
- `archtest` 29 (through the API: a BGroupLayout without a target refuses AddView()) passes before and after.
- Fuzzer with all 22 archive changes: campaign 5, 100,000 mutated archives per seed: seeds 91-98 with the first 21 changes, 98-100, 111 and 121-128 with the final BSlider change, and 127 and 141-147 with all 22. It found two stops that this set now fixes: BSlider hash marks with a huge archived frame (seed 98) and layout weights that are not numbers (seed 127). Seed 143 found a double free of a tab view's page view claimed by two objects of the archive; main has it too, and it is not fixed here. Seeds 92 and 111 and two guarded-heap runs were stopped by the 10 second watchdog while waiting for the app_server (another fuzzing run was drawing on the same desktop); their inputs replay clean. Three guarded-heap runs (20,000 archives each) stopped at a 96 GiB allocation from a fuzzed nested message, which the normal heap refuses (`B_NO_MEMORY`); three ran clean. All 100 inputs saved from earlier campaigns (crashes and stops on main) replay without a crash.


32BIT-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
