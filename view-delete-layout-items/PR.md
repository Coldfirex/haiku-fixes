Title: BView: delete the layout items of a view that has no parent
Branch: view-delete-layout-items

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

A view's layout items point to it, and the view keeps a list of them. `~BView()` removes those items from their layouts and deletes them, but only if the view has a parent with a layout (`_RemoveLayoutItemsFromLayout()` returns early otherwise). Items of any other view stay in their layouts, pointing to freed memory, and the next layout of them uses it.

`BLayout::AddItem()` makes an item's view a child of the layout's target, so the API does not get there, but archives do. A fuzzed `BSplitView` archive whose child list (`_views`) is missing named its two views only through the split layout's items. Unarchiving the layout failed (one item weight for two items), so the unarchive manager deleted the objects nobody had adopted, among them the two views, while the layout kept the item for the first one. Sizing the split view then called through the freed view. A `BGroupView` archive whose layout names a missing item does the same.

Now a view that is deleted always removes and deletes its layout items. `RemoveSelf()` is not changed: a view that is only removed from its parent keeps its items where the parent has no layout, as before. Layout code never deletes views (only items), so removing items from the destructor cannot re-enter a layout that is walking its items; the order in the destructor (children, then the view's own layout, then its items) is the one from e837ee8bc6 and is unchanged.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Such archives then crash again.

## How this was tested

TESTS-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
