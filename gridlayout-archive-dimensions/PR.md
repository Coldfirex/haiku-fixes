Title: BGridLayout: check the item dimensions an archive gives
Branch: gridlayout-archive-dimensions

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

`BGridLayout::ItemUnarchived()` resized the grid for the column, row and spans the archive gives each item without checking them:

- A span of 25 million columns made the grid allocate 25 million columns: the team hung.
- A column plus span that overflows `int32` left the grid as it was, and the item was then entered in all of its cells, writing past the grid array.
- Negative spans were not checked either.
- The time a layout takes grows with the cube of the columns and rows: an item spanning 2050 columns made the first layout of the grid view take 44 seconds (512 columns take a quarter of a second).

Two commits:

1. An item needs a column and row of at least 0, spans of at least 1, and the grid may have at most 256 columns and 256 rows, far more than a layout has (256 take 0.03 seconds); else unarchiving fails with `B_BAD_DATA`, and BLayout removes the item. `AddItem()` is not changed: there the values come from the application.
2. `ItemUnarchived()` stored the archive's dimensions in the item's layout data before it checked them. When it then failed (a missing field, cells already taken, the new checks, no memory), BLayout removed the item, and `ItemRemoved()` cleared the cells the stored dimensions name: cells of other items, cells past the grid array, or, with an empty grid, a NULL array. The dimensions are now read into a local, and the item has no cells until it is entered in the grid.

Haiku master has the same code.

## Revert plan

Revert both commits, the second one first. Nothing depends on them. Such archives then hang or corrupt the heap again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 21 (a real deep BGridView archive, an item in column 1 spanning 2^31 - 1 columns): before, segment violation; after, PASS.
- `archtest` 22 (the same spanning 25,000,000 columns): before, no result in 20 s (killed); after, PASS.
- `archtest` 28 (the same spanning 2050 columns): before, `debugger()` "Calling BeginLineArray with a count <= 0"; after, PASS.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 21, segment violation; 22, no result in 20 s; 28, no result in 20 s. With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
