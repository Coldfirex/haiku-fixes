Title: Archives: one owner for the views of tabs
Branch: tabview-view-owner

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

A tab owns its view and deletes it. When unarchiving fails, the unarchiver deletes every object of the archive that has no owner. Two ways left a tab's view with two owners, and the view was freed twice (`debugger()`: "double free" on main):

- `BUnarchiver::AssumeOwnership()`, which `BTabView::AllUnarchived()` calls for the views of its tabs, finds the object by its archiving token, but the unarchiver clears the token once the object's own `AllUnarchived()` has run. For a view placed before the tab view in the archive it did nothing, so the unarchiver deleted the view on failure. Now the object is looked for by its address (first commit; `BLayout::AllUnarchived()` uses it for its items too).
- Any other view of the archive could take a tab's view as its child, even one that nothing owns (in the fuzzed archive, a view only named as the layout of another). On failure the unarchiver deleted that view with its children. Now `BView::AllUnarchived()` refuses a child that another object owns, unless it is already its child, with `B_BAD_DATA`; it asks the unarchiver through a new private function, `BPrivate::Archiving::IsOwned()` (second commit).

A real archive has one such case: the archived container view of a tab view holds the selected view (with a layout, all of them), which the tab owns, and its `AllUnarchived()` comes after the tab view's. So `BTabView::AllUnarchived()` now adds those views to the container at once, as `Select()` would have if `fSelection` did not already hold the archived value, and the container finds them as its children. A child that an archive names twice is now taken once, where #1379 failed with `B_BAD_DATA`.

Haiku master has the same code.

## Revert plan

Revert the two commits, newest first. Nothing depends on them. Such archives then free a tab's view twice again.

## How this was tested

Rebased onto main 535b0729ea after #1379 and #1382 were merged; the two commits did not change. `libbe.so` was built twice, from that main and from main with this branch, and loaded through `LIBRARY_PATH` (checked that the test build is the one loaded). `archtest` runs one case per process: it builds an archive (real, or real with fields changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line.

The two cases that show the bugs, each run 3 times with the normal heap and 3 times with the guarded heap, on x86_64 and on 32-bit with gcc2 and with gcc 15 (x86); only 50 on x86_64 ran once with the normal heap:
- `archtest` 50, for the first commit (a view holding a tab view whose second tab's view comes before the tab view in the archive, and a later child that fails). Main: stopped in every run (x86_64: "double free"; 32-bit: segment violation; guarded heap: access to freed memory or a protection fault). This branch: PASS in every run.
- `archtest` 70, new, for the second commit (a view that nothing owns, named only as the layout of another, names a tab's view as its child, and a later view fails). Main: stopped in every run, in the same ways. This branch: PASS in every run.

No regressions:
- `archtest` 1 to 55 (58 runs with the guarded heap ones), all three builds: 50 is the only case whose result differs between main and this branch. 13 other cases (3 to 9, 16, 18, 27, 52 to 54) and two guarded heap runs (16, 55) fail on both, from other bugs.
- Real tab view archives (12, 19, 20, 23, 24) also pass 3 of 3 under the guarded heap, on all three builds.

`archtest` 48 and 49, which an earlier version of this text gave as showing the second bug, now pass on main too, also under the guarded heap, so they no longer show it; 70 replaces them.

Earlier version of this branch (same two commits, on main f3139561f5 with the other archive changes): the fuzzed input that found this (campaign 5 seed 143) and the 103 inputs saved from all campaigns replayed without a crash. Not repeated after the rebase.

Machines: **x86_64**, QEMU VM running a test kernel of main c95e3026c6 with other patches (cases 1 to 55), and Dell XPS 15 9560 (i7-7700HQ), RenkuOS build 2419 (guarded heap, 70). **32-bit**, QEMU VM, x86_gcc2 hybrid, RenkuOS build 2732.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)

