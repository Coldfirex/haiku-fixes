Title: BAbstractSpinner: make its archives unarchive
Branch: spinner-textview-item

An archive of a spinner (`BSpinner`, `BDecimalSpinner`) has never unarchived: `instantiate_object()` returns the view, but the unarchiver reports an error and deletes what it made after it. Found while checking the fuzzer's spinner archives; a real archive shows both problems, nothing fuzzed needed.

Two commits.

1. `BAbstractSpinner::TextViewLayoutItem::Instantiate()` made a `LabelLayoutItem`. When a spinner is added to a layout through its label and text view layout items, its archive holds both items. On unarchiving, the spinner's `AllUnarchived()` asked for its text view item as a `TextViewLayoutItem`, got a label item, and failed with `B_BAD_TYPE`. Now `Instantiate()` makes a `TextViewLayoutItem`.
2. A deep archive of a spinner held its children: the text view and the two buttons. They are private classes without `Instantiate()`, so unarchiving them failed, and with them the spinner's `AllUnarchived()` and the whole archive. The archive constructor makes these children anyway, so now the spinner is archived without them.

Seen, not changed here: the archive constructor tests `data->FindInt32("_align") != B_OK`, and the same for `_button_style` and `_divider`. That compares the field's value, not a status, and never reads the archived alignment, button style or divider; the spinner keeps the defaults from `_InitObject()`. Reading them would change how existing archives come back, so it is left for a separate change.

Haiku master has the same code.

## Revert plan

Revert the two commits, the second one first. Nothing depends on them. Spinner archives then fail to unarchive again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5 (main has not changed the Interface Kit or the archive code since; the branch merges cleanly with main 466de7735f), alone and with all 22 archive changes, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 39 (a real deep archive of a BGroupView holding a BSpinner through its label and text view items): before, the layout has no items (syslog "Error in AllUnarchived method of object of type 8BSpinner"); with the first commit only, "looking for class SpinnerTextView"; with both, two items, sized, drawn, deleted.
- Fuzzer with all 22 archive changes: campaign 5, 100,000 mutated archives per seed: seeds 91-98 with the first 21 changes, 98-100, 111 and 121-128 with the final BSlider change, and 127 and 141-147 with all 22. It found two stops that this set now fixes: BSlider hash marks with a huge archived frame (seed 98) and layout weights that are not numbers (seed 127). Seed 143 found a double free of a tab view's page view claimed by two objects of the archive; main has it too, and it is not fixed here. Seeds 92 and 111 and two guarded-heap runs were stopped by the 10 second watchdog while waiting for the app_server (another fuzzing run was drawing on the same desktop); their inputs replay clean. Three guarded-heap runs (20,000 archives each) stopped at a 96 GiB allocation from a fuzzed nested message, which the normal heap refuses (`B_NO_MEMORY`); three ran clean. All 100 inputs saved from earlier campaigns (crashes and stops on main) replay without a crash.


32BIT-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
