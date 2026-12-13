Title: BGridLayout: check the item dimensions an archive gives
Branch: gridlayout-archive-dimensions

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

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

All runs use `libbe.so` built from main f3139561f5, alone and with this change, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

TESTS-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
