Title: BTextControl: always have a text view after unarchiving
Branch: textcontrol-archive-text

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

For a managed archive, `BTextControl` set up its text view only in `AllUnarchived()`, and almost every method uses it (`fText`). It stayed NULL in two cases, and `instantiate_object()` returns the control in both, which then crashed in `Archive()` or `Draw()`:

- `AllUnarchived()` returned before setting it up when `BControl::AllUnarchived()` failed. Now the text view is set up first and the error is returned after (first commit).
- When unarchiving fails elsewhere in the archive, the unarchiver does not call `AllUnarchived()` at all for the objects it has not reached yet. A text control that is a child of another view in such an archive is kept, without a text view (seen through a `BColorControl` with an extra text control child, archived again). Now the archive constructor makes a text view for managed archives too, as it does for old style archives, and `AllUnarchived()` removes it, giving `B_NAVIGABLE` back to the control as `_InitText()` had moved it, before the archived one is looked up (second commit). `BSplitView` gets its layout the same way.

`_InitText()` also took any view named `_input_` as the text input with a `static_cast`; an archive can give that name to another kind of view. Now it uses a `dynamic_cast` and makes a new text input when the view is not one (first commit). It finds that view with `FindView()`, which searches all descendants: with the placeholders of the second commit, a text control nested in another (as in a fuzzed `BColorControl` archive) would take the inner control's placeholder, which the inner control then deletes. So the second commit also makes it look among the control's own children only.

Haiku master has the same code.

## Revert plan

Revert the two commits. Nothing depends on them. Such controls then crash again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5 (main has not changed the Interface Kit or the archive code since; the branch merges cleanly with main 466de7735f), alone, with this change and with all 22 archive changes, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 11 (a real deep archive with the `BView:layout` token out of range, so `BView::AllUnarchived()` fails; archived again, attached, drawn): before, segment violation; after, PASS.
- A fuzzed archive of a text control whose child list named one view twice: with "BView: fix unarchiving of shallow archives and of bad child lists" and without this change, a crash in `BTextView::Alignment()` from `Archive()`; with both, no crash.
- `archtest` 17 (a BTextControl child of a view whose `AllUnarchived()` fails): before, segment violation; after, PASS.
- `archtest` 26 (a BTextControl holding a BTextControl, deep archive without the outer text view) passes before and after; it crashed with an earlier version of the second commit, which took the inner one's text view.
- Fuzzer with all 22 archive changes: campaign 5, 100,000 mutated archives per seed: seeds 91-98 with the first 21 changes, 98-100, 111 and 121-128 with the final BSlider change, and 127 and 141-147 with all 22. It found two stops that this set now fixes: BSlider hash marks with a huge archived frame (seed 98) and layout weights that are not numbers (seed 127). Seed 143 found a double free of a tab view's page view claimed by two objects of the archive; main has it too, and it is not fixed here. Seeds 92 and 111 and two guarded-heap runs were stopped by the 10 second watchdog while waiting for the app_server (another fuzzing run was drawing on the same desktop); their inputs replay clean. Three guarded-heap runs (20,000 archives each) stopped at a 96 GiB allocation from a fuzzed nested message, which the normal heap refuses (`B_NO_MEMORY`); three ran clean. All 100 inputs saved from earlier campaigns (crashes and stops on main) replay without a crash.


32BIT-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
