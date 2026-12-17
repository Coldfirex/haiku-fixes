Title: app_server: keep the FreeType pixel size in range
Branch: appserver-font-pixel-size

`FontEngine::Init()` passed the font size to FreeType as `unsigned(size * 64.0) >> 6`. The size comes from the client: any `BFont` an application sets, including one restored from an archive. Converting a negative size, NaN, or a size above about 67 million to `unsigned` is undefined behaviour.

Sizes above 30 are drawn as outlines, but a negative size or NaN fails that test and goes to the bitmap path. On x86 a size of -12 became a pixel size of 67108852, which FreeType clamps to 65535. A narrow glyph such as "l" or "i" then needs a bitmap of about a gigabyte (wider glyphs are refused by FreeType). On 32-bit the allocation in `decompose_ft_bitmap_subpix()` fails and app_server crashes, taking every application's windows with it. Any application that measures or draws a string with such a font causes this, with no special rights needed. Fuzzing `BArchivable` found it: a `BTextControl` archive with font size -12.

Now a size that is not above 0 (and NaN) gives pixel size 0, FreeType's smallest, and sizes from 65535 up give 65535, the biggest FreeType takes. Sizes in between are converted as before.

The client side has a separate PR: `BFont::GetStringWidths()` leaves the caller's widths unset when app_server refuses such a font. This change does not depend on it.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. On 32-bit, an application using a font with a negative size can then crash app_server again.

## How this was tested

`app_server` built from main 466de7735f with this change (the file is unchanged up to main 25d5ad3271). It was installed by repacking the system package with the new binary, under a Proxmox snapshot, and rolled back afterwards. The test program sets a font of the given size, then measures one string (width, escapements, edges, bounding boxes, shapes, height) and draws it in a window.

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid, `app_server` built with gcc2, test program built with gcc2 and with gcc 15 (x86):
- Before: app_server crashed for size -12 with "l" and "label", and for size -1 with "i", from an ordinary application using the system libraries. Replaying the fuzzed `BTextControl` archive crashed app_server 5 times out of 5.
- After: none of the 16 cases crashed app_server, run from both the gcc2 and the x86 test program. The cases were sizes -12, -1, -1000, -0.5, 0 and NaN with "l", "i" and "label", and size 12 "label". The archive replay did not crash it either (6 runs). Size 12 "label" still measures 27 pixels, as before.

**x86_64**, QEMU VM, RenkuOS nightly built 2026-12-06 (package revision 1):
- Before: app_server survives the same cases (the allocation succeeds on 64-bit), but sizes -12, -1 and -1000 were rendered at 65535 pixels: escapements of -1409 for one "l".
- After: the same cases plus sizes 12, 100000, 1000000000 and infinity with "text", and the archive replay, all ran without a crash. Escapements for the negative sizes are 0. Sizes 12 and 100000 measure as before (21 and 118946 for "text").

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
