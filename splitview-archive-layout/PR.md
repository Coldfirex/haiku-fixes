Title: BSplitView: always have a split layout after unarchiving
Branch: splitview-archive-layout

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

Every `BSplitView` method uses `fSplitLayout`, but the archive constructor left it NULL and only `AllUnarchived()` set it, from the archived layout. So a split view crashed in `Draw()` when its archive had no split layout: a shallow archive, an old style (not managed) archive, for which `AllUnarchived()` is never called, an archive with another kind of layout, and any managed archive whose unarchiving failed, after which the unarchiver calls no `AllUnarchived()` at all. `instantiate_object()` returns the view in all these cases.

Now the archive constructor always makes an empty horizontal split layout, as the default constructor does, and `AllUnarchived()` removes it, before BView adds the children and takes the archived layout, when the archive has a layout of its own. When the archived one is missing or not a split layout, a new empty one is made again (and the wrong kind is still reported as `B_BAD_TYPE`).

Haiku master has the same code.

## Revert plan

Revert the two commits. Nothing depends on them. Split views from such archives then crash again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5, alone and with this change, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 8 (a real shallow archive, two children added after unarchiving, attached, drawn): before, segment violation; after, PASS.
- `archtest` 9 (an archive with only `class`, not managed): before, segment violation; after, PASS.
- Fuzzed archives (shallow managed, old style, and managed with a child of an unknown class): before, crashes in `BSplitLayout::DraggedSplitter()` from `Draw()`; after, no crash.
- Fuzzer with all twelve archive changes: CAMPAIGN-TBD

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` for x86_gcc2 (gcc2) and x86 (gcc 15) built from main and from main with all twelve archive changes; `archtest` built with each compiler. Cases 8 and 9: segment violation before, PASS after, on both.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
