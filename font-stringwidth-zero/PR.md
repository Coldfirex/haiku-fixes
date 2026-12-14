Title: BFont: set the widths to 0 when app_server cannot measure them
Branch: font-stringwidth-zero

`BFont::GetStringWidths()` returned without touching the caller's widths when app_server did not answer with `B_OK`, and app_server refuses to measure with a font size that is not above 0 (or is NaN). `StringWidth(const char*)` passes it an uninitialized float, so with such a font it returned whatever was on the stack (seen: 6.4e-44, 3.5e-43 and 4.5e-41 for sizes 0, -12 and NaN), and `BView::StringWidth()` and every control that lays out text with it used that. A font with such a size can come from an archive (a shelf instantiates archives from any application) or from `SetSize()`. Found while looking at an app_server crash from archive fuzzing.

Now the widths are 0 in that case. `StringWidth(const char*, int32)` already started from 0, but only for a string it could not measure itself.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. `StringWidth()` then returns stack garbage again for a font size that is not above 0.

## How this was tested

`libbe.so` built from main f3139561f5 (`Font.cpp` is unchanged up to main 466de7735f) with this change, loaded through `LIBRARY_PATH`. A test program sets a size on `be_plain_font` and asks `BFont::StringWidth()` and `BView::StringWidth()` for the width of "text".

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- Sizes 0, -0.5, -12, NaN: before, widths like 5.0e-43 and 4.6e-41 (different each run); after, 0.
- Sizes 12 and infinity: 21 and 2 before and after.

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid, test program built with gcc2 and with gcc 15 (x86):
- Sizes 0, -12, NaN: before, widths like 8.6e+32 and 2.8e-36 (gcc2) or 9.0e-44 (x86); after, 0 with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
