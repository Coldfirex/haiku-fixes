Title: BAbstractSpinner: read the alignment, button style and divider
Branch: spinner-archive-settings

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors of the Interface Kit read data another team wrote. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would.

The archive constructor of `BAbstractSpinner` compared the value that `FindInt32(name)` returns with `B_OK`, and `Archive()` writes `_divider` as a float, so it never took `_align`, `_button_style` or `_divider` from the archive: an unarchived `BSpinner` or `BDecimalSpinner` had the default label alignment and buttons, and a divider from its label width, whatever was archived.

Now it reads them with their types. Because the archive may come from another team, it takes only the three label alignments, the three button styles, and a divider inside the frame (not NaN); anything else keeps the default.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Unarchived spinners then lose their alignment, button style and divider again.

## How this was tested

`libbe.so` built from main f3139561f5 (`AbstractSpinner.cpp` is unchanged up to main 466de7735f), with this change alone and with all the archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with fields changed), instantiates it as a shelf would, uses and deletes the object.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 56 (a `BSpinner` with right alignment, plus/minus buttons and divider 40, archived and instantiated): before, FAIL (alignment left, buttons the default, divider 65 from the label); after, PASS.
- `archtest` 57 (the same archive with `_align` 7, `_button_style` 99 and `_divider` NaN): PASS before and after (the defaults are kept).
- With all archive changes: `archtest` 1 to 57, 60 of 60 runs PASS (guarded heap ones included); the 119 inputs saved from all fuzzing campaigns replay without a crash.

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 with all archive changes and this one.
- `archtest` 56 on main: FAIL with both compilers (alignment left, buttons the default, divider 42); 57 passes.
- With the changes: `archtest` 1 to 57 pass with both compilers, 60 of 60 runs each (15, 16 and 55 also under the guarded heap).

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
