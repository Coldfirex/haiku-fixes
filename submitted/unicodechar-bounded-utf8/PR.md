Title: BUnicodeChar: never read past the end in FromUTF8()
Branch: unicodechar-bounded-utf8

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

`BUnicodeChar::FromUTF8()` decoded with ICU's `U8_NEXT_UNSAFE`, which takes the length of a character from its lead byte and reads that many bytes, whatever they are. A string that ends inside a character (a lead byte for three bytes, then the null) made it read past the null, and callers that loop until it returns 0 (`BMenu::_ChooseTrigger()`, `UTF8StringLength()`, the case-insensitive query predicate, `BFormattingConventions`) went on reading memory after the string. The fuzzer found it with a menu archive whose item label ends that way: the guarded heap stopped the read in `BMenu::_CalcTriggers()` when the menu was attached to a window. File names and other text from outside are not always valid UTF-8 either.

Now it decodes with `U8_NEXT` over at most `U8_MAX_LENGTH` bytes up to the null, which stops at the first byte that does not continue the character. A character that is not valid gives U+FFFD and only its bytes are skipped. Valid UTF-8 gives the same code points as before, and the null still gives 0 and is skipped. Before, invalid bytes gave wrong code points too (and could swallow the null), so no caller loses a value it could use.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Strings that are not valid UTF-8 can then be read past their end again.

## How this was tested

`libbe.so` built from main f3139561f5 (the code changed here is unchanged up to main 466de7735f) with the four menu, tool tip and UTF-8 changes alone, and with all 27 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with fields changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 55 (a real menu bar archive whose item label is changed to `"\xe2\x82"`, a lead byte for three bytes then one, attached to a window and drawn), under the guarded heap (`MALLOC_DEBUG=g`): before, it stops on a guard page right after the 3-byte label; after, PASS. Without the guarded heap it passes before too: the read past the end usually lands in memory that is mapped.
- The fuzzed input (campaign 6 seed 232) under the guarded heap: with the other archive changes but not this one, stopped in `BUnicodeChar::FromUTF8()` from `BMenu::_CalcTriggers()`; with it, no crash.
- The 115 inputs saved from all fuzzing campaigns replay without a crash with all archive changes; `archtest` 1 to 55 pass with them (58 runs with the guarded heap ones).

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all archive changes. With the changes, `archtest` 1 to 55 pass with both compilers (15, 16 and 55 also under the guarded heap).
- `archtest` 55 on main under the guarded heap: stopped on the guard page after the label with both compilers. With the changes, it passes with both.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
