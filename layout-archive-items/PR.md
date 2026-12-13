Title: BLayout: check the items an archive names before adding them
Branch: layout-archive-items

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

Three commits.

1. `BLayout::AllUnarchived()` added every item the archive names and took ownership of it. An archive can name the same items in two layouts, the layout itself or one above it, the layout of a view, or the null token: two layouts then owned the same items (a use after free once one of them was deleted, seen when the other was archived), or a layout contained itself. Now unarchiving fails with `B_BAD_DATA` for such an item.
2. A `BViewLayoutItem` from an archive finds its view by token in its constructor. When the token names no view, the item has no view; its own `AllUnarchived()` fails, but the layout that names it unarchives first, adds it and calls its hooks, which use the NULL view: `BCardLayout::ItemAdded()` hides the item (a crash in `BViewLayoutItem::SetVisible()`), and the grid and group layouts ask it for its sizes. Unarchiving the layout now fails with `B_BAD_DATA` for such an item too.
3. An archive can also name, in a view item, the view that owns the layout, or a view above it. Asking the layout for its size then asks the item, which asks its view, which asks the layout again, until the stack runs out (a fuzzed `BCardView` archive did that). Through the API this cannot happen: adding the item makes its view a child of the layout's view. Unarchiving the layout now fails with `B_BAD_DATA` for such an item as well.

Real archives never name an item twice: a layout nested in another one is an item of that one and has no owner view.

Haiku master has the same code.

## Revert plan

Revert the three commits, the last one first. Nothing depends on them. Such archives then crash again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5 (main has not changed the Interface Kit or the archive code since; the branch merges cleanly with main 466de7735f), alone, with this change and with all 22 archive changes, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 13 (a real deep archive of a `BGroupView` with a nested `BGroupLayout` of two buttons, and a string view): passes before and after, two items in the outer layout.
- `archtest` 14 (the same, with the outer layout also naming the inner layout's items): before, segment violation; after, PASS (unarchiving reports the error, no item is owned twice).
- A fuzzed `BGroupView` archive with a duplicated group layout naming itself and the same items: before, `SIGILL` in `BArchiveManager::ArchiveObject()` when archived again (a call through a freed object); after, no crash.
- `archtest` 31 (a BCardView deep archive whose first view item names no view): before, segment violation; after, PASS.
- `archtest` 43 (the same naming the card view itself): before, segment violation (the stack ran out); after, PASS.
- Fuzzer with all 22 archive changes: campaign 5, 100,000 mutated archives per seed: seeds 91-98 with the first 21 changes, 98-100, 111 and 121-128 with the final BSlider change, and 127 and 141-147 with all 22. It found two stops that this set now fixes: BSlider hash marks with a huge archived frame (seed 98) and layout weights that are not numbers (seed 127). Seed 143 found a double free of a tab view's page view claimed by two objects of the archive; main has it too, and it is not fixed here. Seeds 92 and 111 and two guarded-heap runs were stopped by the 10 second watchdog while waiting for the app_server (another fuzzing run was drawing on the same desktop); their inputs replay clean. Three guarded-heap runs (20,000 archives each) stopped at a 96 GiB allocation from a fuzzed nested message, which the normal heap refuses (`B_NO_MEMORY`); three ran clean. All 100 inputs saved from earlier campaigns (crashes and stops on main) replay without a crash.


32BIT-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
