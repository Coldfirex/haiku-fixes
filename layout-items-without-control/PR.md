Title: Interface Kit: control layout items without their control
Branch: layout-items-without-control

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

`BTextControl`, `BMenuField` and `BAbstractSpinner` (`BSpinner`, `BDecimalSpinner`) each have two layout items, one for the label and one for the text view or menu bar, so that a grid layout can line up their parts. An item learns its control from the control: when it is made from an archive, the control's `AllUnarchived()` sets it. In a complete archive the control comes before the layout that holds its items, so the control is set when the layout adopts them. An archive from another team can hold the items without the control, though. Then the items keep a NULL control, and their `IsVisible()`, `SetFrame()`, `BaseMinSize()` and `FrameInParent()` used it. A fuzzed `BCardView` archive whose card layout held a spinner's label item without the spinner crashed the team when the layout asked the item for its minimum size. A `BGroupView` holding the label item of any of the three controls, archived without the control, crashes the same way.

Now an item without its control is hidden and takes no space: `IsVisible()` returns false, `BaseMinSize()` returns the unset size the label item already returns for a control without a label, `SetFrame()` only stores the frame, and `FrameInParent()` returns it. Nothing changes for items with their control.

I didn't add the check to `BLayout::AllUnarchived()`, as the `layout-archive-items` change in this batch does for `BViewLayoutItem`. The classes are private to each control, and refusing every item without a view would also refuse items an application made without one.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Archives holding the items without their control then crash the team again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 40, 41, 42 (a real deep archive of a BGroupView holding a BSpinner, a BTextControl or a BMenuField through its label item, with the control left out of the child list): before, segment violation; after, PASS (the items take no space).
- `archtest` 39 (the same BSpinner archive complete, with spinner-textview-item) passes: real archives are unchanged.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 40, segment violation; 41, segment violation; 42, segment violation. With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
