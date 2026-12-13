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

TESTS-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
