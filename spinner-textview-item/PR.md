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

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 39 (a real deep archive of a BGroupView holding a BSpinner through its label and text view items): before, the layout has no items (syslog "Error in AllUnarchived method of object of type 8BSpinner"); with the first commit only, "looking for class SpinnerTextView"; with both, two items, sized, drawn, deleted.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 39, FAIL (no view or no layout items). With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
