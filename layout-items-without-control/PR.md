Title: Interface Kit: control layout items without their control
Branch: layout-items-without-control

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

`BTextControl`, `BMenuField` and `BAbstractSpinner` (`BSpinner`, `BDecimalSpinner`) each have two layout items, one for the label and one for the text view or menu bar, so that a grid layout can line up their parts. An item learns its control from the control: when it is made from an archive, the control's `AllUnarchived()` sets it. In a complete archive the control comes before the layout that holds its items, so the control is set when the layout adopts them. An archive from another team can hold the items without the control, though. Then the items keep a NULL control, and their `IsVisible()`, `SetFrame()`, `BaseMinSize()` and `FrameInParent()` used it. A fuzzed `BCardView` archive whose card layout held a spinner's label item without the spinner crashed the team when the layout asked the item for its minimum size. A `BGroupView` holding the label item of any of the three controls, archived without the control, crashes the same way.

Now an item without its control is hidden and takes no space: `IsVisible()` returns false, `BaseMinSize()` returns the unset size the label item already returns for a control without a label, `SetFrame()` only stores the frame, and `FrameInParent()` returns it. Nothing changes for items with their control.

I didn't add the check to `BLayout::AllUnarchived()`, as the `layout-archive-items` change in this batch does for `BViewLayoutItem`. The classes are private to each control, and refusing every item without a view would also refuse items an application made without one.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Archives holding the items without their control then crash the team again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5 (main has not changed the Interface Kit or the archive code since; the branch merges cleanly with main 466de7735f), alone and with all 22 archive changes, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 40, 41, 42 (a real deep archive of a BGroupView holding a BSpinner, a BTextControl or a BMenuField through its label item, with the control left out of the child list): before, segment violation; after, PASS (the items take no space).
- `archtest` 39 (the same BSpinner archive complete, with spinner-textview-item) passes: real archives are unchanged.
- Fuzzer with all 22 archive changes: campaign 5, 100,000 mutated archives per seed: seeds 91-98 with the first 21 changes, 98-100, 111 and 121-128 with the final BSlider change, and 127 and 141-147 with all 22. It found two stops that this set now fixes: BSlider hash marks with a huge archived frame (seed 98) and layout weights that are not numbers (seed 127). Seed 143 found a double free of a tab view's page view claimed by two objects of the archive; main has it too, and it is not fixed here. Seeds 92 and 111 and two guarded-heap runs were stopped by the 10 second watchdog while waiting for the app_server (another fuzzing run was drawing on the same desktop); their inputs replay clean. Three guarded-heap runs (20,000 archives each) stopped at a 96 GiB allocation from a fuzzed nested message, which the normal heap refuses (`B_NO_MEMORY`); three ran clean. All 100 inputs saved from earlier campaigns (crashes and stops on main) replay without a crash.


32BIT-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
