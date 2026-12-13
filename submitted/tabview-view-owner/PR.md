Title: Archives: one owner for the views of tabs
Branch: tabview-view-owner

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

**Depends on** "BTabView: fix unarchiving of tab views" and "BView: fix unarchiving of shallow archives and of bad child lists": this branch holds their commits too. Only the last two commits are new.

A tab owns its view and deletes it. When unarchiving fails, the unarchiver deletes every object of the archive that has no owner. Two ways left a tab's view with two owners, and the view was freed twice (`debugger()`: "double free" in `~BTab()` from `~BTabView()`, on main too):

- `BUnarchiver::AssumeOwnership()`, which `BTabView::AllUnarchived()` calls for the views of its tabs, finds the object by its archiving token, but the unarchiver clears the token once the object's own `AllUnarchived()` has run. For a view placed before the tab view in the archive it did nothing, so the unarchiver deleted the view on failure. Now the object is looked for by its address (first commit; `BLayout::AllUnarchived()` uses it for its items too).
- Any other view of the archive could take a tab's view as its child, even one that nothing owns (in the fuzzed archive, a view only named as the layout of another). On failure the unarchiver deleted that view with its children. Now `BView::AllUnarchived()` refuses a child that another object owns, unless it is already its child, with `B_BAD_DATA`; it asks the unarchiver through a new private function, `BPrivate::Archiving::IsOwned()` (second commit).

A real archive has one such case: the archived container view of a tab view holds the selected view (with a layout, all of them), which the tab owns, and its `AllUnarchived()` comes after the tab view's. So `BTabView::AllUnarchived()` now adds those views to the container at once, as `Select()` would have if `fSelection` did not already hold the archived value, and the container finds them as its children. A child that an archive names twice is now taken once, where the BView change this depends on failed with `B_BAD_DATA`.

Haiku master has the same code.

## Revert plan

Revert the two new commits, newest first. Nothing depends on them. Such archives then free a tab's view twice again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) with this branch alone, and with all archive changes (the 22 others plus this one), loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with fields changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 48 (a real deep archive of a tab view with two tabs, the first selected, changed as the fuzzed input: the tab view does not name its container as its child, the first tab's view names the container as its layout, the second tab's view names a layout token out of range): before, general protection fault on main and `debugger()` "double free" with the two branches this depends on; after, PASS (unarchiving fails, nothing freed twice).
- `archtest` 49 (the same with the second tab selected, so the view taken is not the selected one): before, "double free" on main and with the two branches; after, PASS.
- `archtest` 50 (a view holding a tab view whose second tab's view comes before the tab view in the archive, and a later child that fails): before, general protection fault on main, "double free" with the two branches; after, PASS.
- The fuzzed input itself (campaign 5 seed 143): before, "double free" in `~BTab()`; after, no crash.
- Real tab view archives still unarchive as before: `archtest` 12, 19, 20, 23 and 24 PASS with this branch alone, and 1 to 50 with all archive changes (52 runs with the guarded heap ones).
- The 103 inputs saved from all fuzzing campaigns replay without a crash with all archive changes.

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all archive changes. With the changes, `archtest` 1 to 50 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers): 48, 49 and 50, segment violation. With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
