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

All runs use `libbe.so` built from main f3139561f5, alone and with this change, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 5 (a real shallow archive, `Archive(&a, false)`, of a `BMenuField`): before, `AllUnarchived()` fails (syslog "Error in AllUnarchived method of object of type 10BMenuField"), the field has no menu bar and crashes in `BWindow::AddChild()`; after, a menu bar with one item, attached, deleted, no syslog error. The fuzzer reduced its first crash in this area to `{ "class": "BMenuField", "_managed_archive": true }`.
- `archtest` 10 (a real deep archive of a view with one child, the child token listed twice): before, `debugger()` "AddChild failed - the view already has a parent."; after, one child, attached, deleted.
- Fuzzer with all twelve archive changes: CAMPAIGN-TBD

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` for x86_gcc2 (gcc2) and x86 (gcc 15) built from main and from main with all twelve archive changes; `archtest` built with each compiler. Cases 5 and 10: no menu bar and `debugger()` before, PASS after, on both.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
