Title: BColorControl: check what the archive constructor reads
Branch: colorcontrol-archive-layout

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

The archive constructor of BColorControl had four problems:

- It read `_layout`, `_csize` and `_use_off` into uninitialized variables, so a missing field left garbage, and it took any `_layout`. `_InitData()` divides by the number of columns the layout gives, so layout 0 (or a missing field that happened to be 0) stopped the team with a division by zero. Now the variables have the defaults of the other constructors and only the five `color_control_layout` values are accepted.
- It cast whatever views were named `_red`, `_green` and `_blue` to `BTextControl*`, and when they were missing it did not make new ones, so `_InitData()` crashed on NULL or used another kind of view as a text control. Now it checks them with `dynamic_cast` and makes new text fields as the other constructors do when any is missing, of another kind, or has no text view. The last case happens when unarchiving a managed archive fails: the unarchiver then stops calling `AllUnarchived()`, and the archived text controls stay without a text view. The text fields are looked for among the control's own children only: `FindView()` also finds those of a color control nested in this one, which the outer one would then use, or remove and delete.
- The value was set before the text fields existed; it is set after them now.
- It took any cell size. The cell size sets the size of the control, and the color ramps are drawn with a line for each pixel of their width: a fuzzed archive with a cell size of 786432 made a palette 25 million pixels wide, and drawing it did not end (on main it crashed in `BView::AddLine()` instead). Now an archived cell size that is not positive or is larger than 256 becomes the default, 8. `SetCellSize()`, where the size comes from the application, is not changed.

The `B_SCREEN_CHANGED` rebuild, which calls `_InitData()` with an archive of the control, finds valid text fields and behaves as before.

Haiku master has the same code.

## Revert plan

Revert the three commits. Nothing depends on them. Bad archives then crash the receiving team again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5 (main has not changed the Interface Kit or the archive code since; the branch merges cleanly with main 466de7735f), alone, with this change and with all 22 archive changes, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 1 (an archive with only `class`): before, `Divide error`; after, PASS (instantiated, drawn, deleted).
- `archtest` 2 (a real archive with `_layout` 0 and `_red` replaced by a BStringView): before, `Divide error`; after, PASS.
- A fuzzed managed archive whose text controls were half made: before the second commit, a crash in `BTextView::SetAlignment()` from `_InitData()`; after, no crash.
- A real deep archive (`Archive(&a, true)`): the archived `_red`/`_green`/`_blue` controls are used, with their text views, before and after.
- `archtest` 25 (a real deep archive: value set, archived again) passes before and after.
- `archtest` 37 (a real deep archive with a cell size of 786432, resized to its preferred size and drawn): before, no result in 20 s (killed); after, PASS (516 pixels wide).
- `archtest` 38 (a color control holding another, deep archive without the outer `_red`): before, segment violation; after, PASS.
- Fuzzer with all 22 archive changes: campaign 5, 100,000 mutated archives per seed: seeds 91-98 with the first 21 changes, 98-100, 111 and 121-128 with the final BSlider change, and 127 and 141-147 with all 22. It found two stops that this set now fixes: BSlider hash marks with a huge archived frame (seed 98) and layout weights that are not numbers (seed 127). Seed 143 found a double free of a tab view's page view claimed by two objects of the archive; main has it too, and it is not fixed here. Seeds 92 and 111 and two guarded-heap runs were stopped by the 10 second watchdog while waiting for the app_server (another fuzzing run was drawing on the same desktop); their inputs replay clean. Three guarded-heap runs (20,000 archives each) stopped at a 96 GiB allocation from a fuzzed nested message, which the normal heap refuses (`B_NO_MEMORY`); three ran clean. All 100 inputs saved from earlier campaigns (crashes and stops on main) replay without a crash.


32BIT-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
