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

TESTS-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
