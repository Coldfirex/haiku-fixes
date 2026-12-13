Title: BTextControl: always have a text view after unarchiving
Branch: textcontrol-archive-text

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

For a managed archive, `BTextControl` set up its text view only in `AllUnarchived()`, and almost every method uses it (`fText`). It stayed NULL in two cases, and `instantiate_object()` returns the control in both, which then crashed in `Archive()` or `Draw()`:

- `AllUnarchived()` returned before setting it up when `BControl::AllUnarchived()` failed. Now the text view is set up first and the error is returned after (first commit).
- When unarchiving fails elsewhere in the archive, the unarchiver does not call `AllUnarchived()` at all for the objects it has not reached yet. A text control that is a child of another view in such an archive is kept, without a text view (seen through a `BColorControl` with an extra text control child, archived again). Now the archive constructor makes a text view for managed archives too, as it does for old style archives, and `AllUnarchived()` removes it, giving `B_NAVIGABLE` back to the control as `_InitText()` had moved it, before the archived one is looked up (second commit). `BSplitView` gets its layout the same way.

`_InitText()` also took any view named `_input_` as the text input with a `static_cast`; an archive can give that name to another kind of view. Now it uses a `dynamic_cast` and makes a new text input when the view is not one (first commit). It finds that view with `FindView()`, which searches all descendants: with the placeholders of the second commit, a text control nested in another (as in a fuzzed `BColorControl` archive) would take the inner control's placeholder, which the inner control then deletes. So the second commit also makes it look among the control's own children only.

Haiku master has the same code.

## Revert plan

Revert the two commits. Nothing depends on them. Such controls then crash again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 11 (a real deep archive with the `BView:layout` token out of range, so `BView::AllUnarchived()` fails; archived again, attached, drawn): before, segment violation; after, PASS.
- A fuzzed archive of a text control whose child list named one view twice: with "BView: fix unarchiving of shallow archives and of bad child lists" and without this change, a crash in `BTextView::Alignment()` from `Archive()`; with both, no crash.
- `archtest` 17 (a BTextControl child of a view whose `AllUnarchived()` fails): before, segment violation; after, PASS.
- `archtest` 26 (a BTextControl holding a BTextControl, deep archive without the outer text view) passes before and after; it crashed with an earlier version of the second commit, which took the inner one's text view.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 11, segment violation; 17, segment violation; 26 passes. With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
