Title: BView: fix unarchiving of shallow archives and of bad child lists
Branch: view-unarchive-layout

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

Two problems in `BView::AllUnarchived()`, one commit each:

- `Archive()` adds the `BView:layout` field only to deep archives, but `AllUnarchived()` looked it up in every managed archive, and a missing field is an error. So `AllUnarchived()` failed for every shallow managed archive of a view, and subclasses that finish their setup in `AllUnarchived()` after BView's were left half made: a `BMenuField` from `Archive(&archive, false)` had no menu bar and crashed when added to a window. Now the layout is looked up only when the archive has one.
- A managed archive names the child views by token, and `AllUnarchived()` added each with `_AddChild()`. An archive can name the same view twice, the view itself or one above it, or the null token; `_AddChild()` then calls `debugger()` ("the view already has a parent", "cannot add a view to itself"), or the views form a loop. Now unarchiving fails with `B_BAD_DATA` for such a child (the null token already failed).

Haiku master has the same code.

## Revert plan

Revert the two commits (each can be reverted alone). Nothing depends on them. Shallow managed archives then fail to unarchive again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5 (main has not changed the Interface Kit or the archive code since; the branch merges cleanly with main 466de7735f), alone, with this change and with all 22 archive changes, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 5 (a real shallow archive, `Archive(&a, false)`, of a `BMenuField`): before, `AllUnarchived()` fails (syslog "Error in AllUnarchived method of object of type 10BMenuField"), the field has no menu bar and crashes in `BWindow::AddChild()`; after, a menu bar with one item, attached, deleted, no syslog error. The fuzzer reduced its first crash in this area to `{ "class": "BMenuField", "_managed_archive": true }`.
- `archtest` 10 (a real deep archive of a view with one child, the child token listed twice): before, `debugger()` "AddChild failed - the view already has a parent."; after, one child, attached, deleted.
- Fuzzer with all 22 archive changes: campaign 5, seeds 91-98 and (with the final BSlider change) 98-100 and 111, 100,000 mutated archives each: seed 98 found the BSlider stop fixed in slider-hashmark-count, and nothing else crashed or called `debugger()` in libbe. Seeds 92 and 111 and two runs under the guarded heap were stopped by the 10 second watchdog while waiting for the app_server (another fuzzing run was drawing on the same desktop); their inputs replay clean. Two guarded-heap runs stopped at a 96 GiB allocation from a fuzzed nested message, which the normal heap refuses (`B_NO_MEMORY`). All 97 inputs saved from earlier campaigns (crashes and stops on main) replay without a crash.

32BIT-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
