Title: BView: delete the layout items of a view that has no parent
Branch: view-delete-layout-items

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

A view's layout items point to it, and the view keeps a list of them. `~BView()` removes those items from their layouts and deletes them, but only if the view has a parent with a layout (`_RemoveLayoutItemsFromLayout()` returns early otherwise). Items of any other view stay in their layouts, pointing to freed memory, and the next layout of them uses it.

`BLayout::AddItem()` makes an item's view a child of the layout's target, so the API does not get there, but archives do. A fuzzed `BSplitView` archive whose child list (`_views`) is missing named its two views only through the split layout's items. Unarchiving the layout failed (one item weight for two items), so the unarchive manager deleted the objects nobody had adopted, among them the two views, while the layout kept the item for the first one. Sizing the split view then called through the freed view. A `BGroupView` archive whose layout names a missing item does the same.

Now a view that is deleted always removes and deletes its layout items. `RemoveSelf()` is not changed: a view that is only removed from its parent keeps its items where the parent has no layout, as before. Layout code never deletes views (only items), so removing items from the destructor cannot re-enter a layout that is walking its items; the order in the destructor (children, then the view's own layout, then its items) is the one from e837ee8bc6 and is unchanged.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Such archives then crash again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 30 (a BSplitView deep archive without its child list and with one item weight for two items: the layout fails and the views are deleted): before, segment violation; after, PASS.
- `archtest` 29 (through the API: a BGroupLayout without a target refuses AddView()) passes before and after.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 30, PASS (gcc2), segment violation (x86); 29 passes. With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
