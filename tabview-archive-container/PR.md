Title: BTabView: fix unarchiving when it fails half way
Branch: tabview-archive-container

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

Two problems in `BTabView::AllUnarchived()`, one commit each:

- For a managed archive, the archive constructor leaves `fContainerView` NULL and `AllUnarchived()` sets it, but only after `BView::AllUnarchived()` succeeded. `instantiate_object()` returns the tab view anyway, and most methods use the container view (a crash in `MinSize()`). Now the container view is set up first and the error is returned after.
- Each tab's view is taken without the unarchiver handing over ownership (the selected tab's view is also a child of the container, which owns it) and given to the tab, which deletes it. When unarchiving failed after that, the unarchiver deleted the views of the other tabs as unowned, and deleting the tab view freed them again (`debugger()`: "double free"). Now the unarchiver is told that the tab owns its view.

Haiku master has the same code.

## Revert plan

Revert the two commits. Nothing depends on them. Such tab views then crash again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5, alone and with this change, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), nightly hrev60072 (2027-18).
- A fuzzed archive of a tab view whose `BView::AllUnarchived()` failed: before, a crash in `BTabView::MinSize()` (NULL); after the first commit, no crash.
- A fuzzed archive with two tabs that fails after the first: with the first commit only, `debugger()` "double free" in `~BTab()` from `~BTabView()`; with both, no crash.
- `archtest` 12 (a real deep archive with the layout token out of range) passes before and after; it does not reach these paths.
- Fuzzer with all twelve archive changes: CAMPAIGN-TBD

**32-bit**, QEMU VM, nightly 2027-1 x86_gcc2 hybrid: `libbe.so` for x86_gcc2 (gcc2) and x86 (gcc 15) built from main and from main with all twelve archive changes; `archtest` built with each compiler. `archtest` 1 to 14 pass with all twelve changes on both; the fuzzed inputs were run on x86_64 only.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
