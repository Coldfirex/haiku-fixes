Title: BDragger: no target when the parent or child of its relation is missing
Branch: dragger-archive-relation

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

A `BDragger` made from an archive has no target yet. When it is attached it finds the target from its relation, which it read from the archive (`_rel`): its parent or its first child. `_DetermineRelationship()` took whatever `Parent()` or `ChildAt(0)` returned, NULL included, and went on. For a parent relation it then asked the parent for its bounds, so a dragger added to a window directly (no parent) crashed in `AttachedToWindow()`. Two fuzzed `BDragger` archives did that.

Now `_DetermineRelationship()` returns `B_ERROR` when the parent or child is missing, as it already did for an unknown relation. A dragger without a target is already handled everywhere else: `MouseDown()` and `PopUp()` check for it, and dragging needs it.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. A dragger with a parent relation and no parent then crashes the team again when it is attached.

## How this was tested

TESTS-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
