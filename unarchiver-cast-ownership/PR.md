Title: BUnarchiver: take ownership only of an object of the right type
Branch: unarchiver-cast-ownership

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

`BUnarchiver::FindObject<T>()` and `GetObject<T>()` took ownership of the object a token names, then cast it to `T`, and when the cast failed gave the ownership up again, so that the unarchiver deletes the object if unarchiving fails. Giving it up also undid an ownership taken before by someone else.

An archive that names a view's child also as the view's `BView:layout` shows it: `BView::AllUnarchived()` adds the child (taking ownership), then asks for the layout, whose cast fails, which marks the child as not owned. Unarchiving fails, the unarchiver deletes the child, and the view, which `instantiate_object()` returns anyway, still has it as a child and, for a `BTextControl` or a `BMenuField`, as its text view or menu bar.

Now the object is looked up without taking ownership, and ownership is taken once the cast succeeded. An object of the wrong type that nothing else owns is still deleted when unarchiving fails, as before. The templates are inline in `<Archivable.h>`, so applications built before keep the old behaviour; libbe's own classes get the new one.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Such archives then free a view that is still in use again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 16 (a real BTextControl deep archive naming its text view also as its layout): before, segment violation (guarded heap: segfault); after, PASS on both heaps.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 16, segment violation; 16 under the guarded heap, generic segfault. With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
