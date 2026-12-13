Title: BTabView: fix unarchiving of tab views
Branch: tabview-archive-container

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

Five problems in unarchiving a `BTabView`, one commit each:

- For a managed archive, `AllUnarchived()` set `fContainerView` only after `BView::AllUnarchived()` succeeded, but `instantiate_object()` returns the tab view anyway and most methods use the container view (a crash in `MinSize()`). Now the container view is set up first and the error returned after.
- Each tab's view was given to the tab, which deletes it, without the unarchiver handing over ownership: when unarchiving failed later, the unarchiver deleted those views too (`debugger()`: "double free"). Now the unarchiver is told that the tab owns its view.
- When unarchiving fails elsewhere, the unarchiver calls no `AllUnarchived()` for the objects it has not reached, and a tab view inside such an archive had no container view. Now the archive constructor makes one for managed archives too, as for old style archives, and `AllUnarchived()` removes it (and its layout) before taking the archived ones.
- `AllUnarchived()` did not tell the tabs their tab view, as `AddTab()` does, so `BTab::SetEnabled()` on an unarchived tab called `Invalidate()` on NULL, with real archives too. Now it does.
- A tab's view can be the tab view or a view above it (a loop: the team hangs), a child of another view or another tab's view, and a tab can be named twice or be in two tab views (deleted twice). Now only a tab in no tab view, with a view no other tab has, without a parent or in the container view, is taken; else `B_BAD_DATA`.

Not fixed here (main has it too): a view of the archive that no parent owns can later take a tab's view as its child; if unarchiving then fails, both delete it. "Archives: one owner for the views of tabs" fixes it on top of this one.

Haiku master has the same code.

## Revert plan

Revert the five commits (each can be reverted alone, newest first). Nothing depends on them. Such tab views then crash or hang again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- A fuzzed archive of a tab view whose `BView::AllUnarchived()` failed: before, a crash in `BTabView::MinSize()` (NULL); after the first commit, no crash.
- A fuzzed archive with two tabs that fails after the first: with the first commit only, `debugger()` "double free" in `~BTab()`; with both, no crash.
- `archtest` 12 (a real deep archive, bad layout token) passes before and after.
- `archtest` 19 (a BTabView child of a view whose `AllUnarchived()` fails): before, segment violation; after, PASS.
- `archtest` 20 (a deep archive naming the tab view as its tab's view): before, `debugger()` "AddChild failed - the view already has a parent."; after, PASS (refused).
- `archtest` 23 (two tabs, the first named twice): before, `debugger()` "double free"; after, PASS.
- `archtest` 24 (a real deep archive, a tab disabled after unarchiving): before, segment violation; after, PASS.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 19, segment violation; 20, `debugger()` "AddChild failed - the view already has a parent."; 23, `debugger()` "double free"; 24, segment violation; 12 passes. With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
