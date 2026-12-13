Title: BSplitView: always have a split layout after unarchiving
Branch: splitview-archive-layout

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

Every `BSplitView` method uses `fSplitLayout`, but the archive constructor left it NULL and only `AllUnarchived()` set it, from the archived layout. So a split view crashed in `Draw()` when its archive had no split layout: a shallow archive, an old style (not managed) archive, for which `AllUnarchived()` is never called, an archive with another kind of layout, and any managed archive whose unarchiving failed, after which the unarchiver calls no `AllUnarchived()` at all. `instantiate_object()` returns the view in all these cases.

Now the archive constructor always makes an empty horizontal split layout, as the default constructor does, and `AllUnarchived()` removes it, before BView adds the children and takes the archived layout, when the archive has a layout of its own. When the archived one is missing or not a split layout, a new empty one is made again (and the wrong kind is still reported as `B_BAD_TYPE`).

Haiku master has the same code.

## Revert plan

Revert the two commits. Nothing depends on them. Split views from such archives then crash again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 8 (a real shallow archive, two children added after unarchiving, attached, drawn): before, segment violation; after, PASS.
- `archtest` 9 (an archive with only `class`, not managed): before, segment violation; after, PASS.
- Fuzzed archives (shallow managed, old style, and managed with a child of an unknown class): before, crashes in `BSplitLayout::DraggedSplitter()` from `Draw()`; after, no crash.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 8, segment violation; 9, segment violation. With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
