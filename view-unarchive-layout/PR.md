Title: BView: fix unarchiving of shallow archives and of bad child lists
Branch: view-unarchive-layout

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

Two problems in `BView::AllUnarchived()`, one commit each:

- `Archive()` adds the `BView:layout` field only to deep archives, but `AllUnarchived()` looked it up in every managed archive, and a missing field is an error. So `AllUnarchived()` failed for every shallow managed archive of a view, and subclasses that finish their setup in `AllUnarchived()` after BView's were left half made: a `BMenuField` from `Archive(&archive, false)` had no menu bar and crashed when added to a window. Now the layout is looked up only when the archive has one.
- A managed archive names the child views by token, and `AllUnarchived()` added each with `_AddChild()`. An archive can name the same view twice, the view itself or one above it, or the null token; `_AddChild()` then calls `debugger()` ("the view already has a parent", "cannot add a view to itself"), or the views form a loop. Now unarchiving fails with `B_BAD_DATA` for such a child (the null token already failed).

Haiku master has the same code.

## Revert plan

Revert the two commits (each can be reverted alone). Nothing depends on them. Shallow managed archives then fail to unarchive again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 5 (a real shallow archive, `Archive(&a, false)`, of a `BMenuField`): before, `AllUnarchived()` fails (syslog "Error in AllUnarchived method of object of type 10BMenuField"), the field has no menu bar and crashes in `BWindow::AddChild()`; after, a menu bar with one item, attached, deleted, no syslog error. The fuzzer reduced its first crash in this area to `{ "class": "BMenuField", "_managed_archive": true }`.
- `archtest` 10 (a real deep archive of a view with one child, the child token listed twice): before, `debugger()` "AddChild failed - the view already has a parent."; after, one child, attached, deleted.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 5, FAIL (no menu field or no menu bar); 10, `debugger()` "AddChild failed - the view already has a parent.". With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
