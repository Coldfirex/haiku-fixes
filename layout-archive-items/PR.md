Title: BLayout: check the items an archive names before adding them
Branch: layout-archive-items

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

Three commits.

1. `BLayout::AllUnarchived()` added every item the archive names and took ownership of it. An archive can name the same items in two layouts, the layout itself or one above it, the layout of a view, or the null token: two layouts then owned the same items (a use after free once one of them was deleted, seen when the other was archived), or a layout contained itself. Now unarchiving fails with `B_BAD_DATA` for such an item.
2. A `BViewLayoutItem` from an archive finds its view by token in its constructor. When the token names no view, the item has no view; its own `AllUnarchived()` fails, but the layout that names it unarchives first, adds it and calls its hooks, which use the NULL view: `BCardLayout::ItemAdded()` hides the item (a crash in `BViewLayoutItem::SetVisible()`), and the grid and group layouts ask it for its sizes. Unarchiving the layout now fails with `B_BAD_DATA` for such an item too.
3. An archive can also name, in a view item, the view that owns the layout, or a view above it. Asking the layout for its size then asks the item, which asks its view, which asks the layout again, until the stack runs out (a fuzzed `BCardView` archive did that). Through the API this cannot happen: adding the item makes its view a child of the layout's view. Unarchiving the layout now fails with `B_BAD_DATA` for such an item as well.

Real archives never name an item twice: a layout nested in another one is an item of that one and has no owner view.

Haiku master has the same code.

## Revert plan

Revert the three commits, the last one first. Nothing depends on them. Such archives then crash again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 13 (a real deep archive of a `BGroupView` with a nested `BGroupLayout` of two buttons, and a string view): passes before and after, two items in the outer layout.
- `archtest` 14 (the same, with the outer layout also naming the inner layout's items): before, segment violation; after, PASS (unarchiving reports the error, no item is owned twice).
- A fuzzed `BGroupView` archive with a duplicated group layout naming itself and the same items: before, `SIGILL` in `BArchiveManager::ArchiveObject()` when archived again (a call through a freed object); after, no crash.
- `archtest` 31 (a BCardView deep archive whose first view item names no view): before, segment violation; after, PASS.
- `archtest` 43 (the same naming the card view itself): before, segment violation (the stack ran out); after, PASS.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 14, `debugger()` "double free" (gcc2), segment violation (x86); 31, segment violation; 43, segment violation; 13 passes. With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
