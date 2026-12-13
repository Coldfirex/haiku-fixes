Title: BUnarchiver: take ownership only of an object of the right type
Branch: unarchiver-cast-ownership

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

`BUnarchiver::FindObject<T>()` and `GetObject<T>()` took ownership of the object a token names, then cast it to `T`, and when the cast failed gave the ownership up again, so that the unarchiver deletes the object if unarchiving fails. Giving it up also undid an ownership taken before by someone else.

An archive that names a view's child also as the view's `BView:layout` shows it: `BView::AllUnarchived()` adds the child (taking ownership), then asks for the layout, whose cast fails, which marks the child as not owned. Unarchiving fails, the unarchiver deletes the child, and the view, which `instantiate_object()` returns anyway, still has it as a child and, for a `BTextControl` or a `BMenuField`, as its text view or menu bar.

Now the object is looked up without taking ownership, and ownership is taken once the cast succeeded. An object of the wrong type that nothing else owns is still deleted when unarchiving fails, as before. The templates are inline in `<Archivable.h>`, so applications built before keep the old behaviour; libbe's own classes get the new one.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Such archives then free a view that is still in use again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5 (main has not changed the Interface Kit or the archive code since; the branch merges cleanly with main 466de7735f), alone, with this change and with all 22 archive changes, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 16 (a real BTextControl deep archive naming its text view also as its layout): before, segment violation (guarded heap: segfault); after, PASS on both heaps.
- Fuzzer with all 22 archive changes: campaign 5, seeds 91-98 and (with the final BSlider change) 98-100 and 111, 100,000 mutated archives each: seed 98 found the BSlider stop fixed in slider-hashmark-count, and nothing else crashed or called `debugger()` in libbe. Seeds 92 and 111 and two runs under the guarded heap were stopped by the 10 second watchdog while waiting for the app_server (another fuzzing run was drawing on the same desktop); their inputs replay clean. Two guarded-heap runs stopped at a 96 GiB allocation from a fuzzed nested message, which the normal heap refuses (`B_NO_MEMORY`). All 97 inputs saved from earlier campaigns (crashes and stops on main) replay without a crash.

32BIT-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
