Title: BTextControl: make the text view when unarchiving fails
Branch: textcontrol-archive-text

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

For a managed archive, `BTextControl` sets up its text view in `AllUnarchived()`, but returned before doing so when `BControl::AllUnarchived()` failed, which left `fText` NULL. `instantiate_object()` returns the control anyway, and almost every method uses `fText`, so such a control crashed in `Archive()` or `Draw()`. Now the text view is set up first and the error is returned after.

`_InitText()` also took any child named `_input_` as the text input with a `static_cast`; an archive can give that name to another kind of view. Now it uses a `dynamic_cast` and makes a new text input when the child is not one.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Such controls then crash again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5, alone and with this change, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), nightly hrev60072 (2027-18).
- `archtest` 11 (a real deep archive with the `BView:layout` token out of range, so `BView::AllUnarchived()` fails; archived again, attached, drawn): before, segment violation; after, PASS.
- A fuzzed archive of a text control whose child list named one view twice: with "BView: fix unarchiving of shallow archives and of bad child lists" and without this change, a crash in `BTextView::Alignment()` from `Archive()`; with both, no crash.
- Fuzzer with all twelve archive changes: CAMPAIGN-TBD

**32-bit**, QEMU VM, nightly 2027-1 x86_gcc2 hybrid: `libbe.so` for x86_gcc2 (gcc2) and x86 (gcc 15) built from main and from main with all twelve archive changes; `archtest` built with each compiler. Case 11: segment violation before, PASS after, on both.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
