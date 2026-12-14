Title: package: bound the string count of a package file section
Branch: hpkg-strings-count

The readers of package (`.hpkg`) and repository (`.hpkr`) files parse data from outside: pkgman reads repository files downloaded from the network, and the `package` tool, `BPackageInfo`, Installer and HaikuDepot read packages a user downloads. packagefs and the boot loader build the same reader (`ReaderImplBase.cpp`). Found by fuzzing `BPackageReader`, `BPackageInfo::ReadFromPackageFile()` and `BRepositoryReader` with mutated real packages and repositories.

The header gives the number of strings of each section, and `ParseStrings()` allocates a table with one pointer per string before it looks at them. The count was only checked against zero. A count near 2^64 (2^61 is enough on 64 bit, a 32-bit count on 32 bit) overflows the size of the `new[]`: even the nothrow `new[]` then throws `std::bad_array_new_length`, which no reader catches, so the team aborts. `package list` on a package whose TOC string count is 0xffffffffffffffff aborts.

Each string has at least one character and its null, so a section with `stringsLength` bytes of strings has at most `stringsLength / 2` strings. Now `InitSection()` refuses a bigger count, as it already refuses other bad string section descriptions, and so does the version 1 reader in `ParseStrings()` (it checked its TOC count against the length, its attribute count not at all).

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. A package or repository file with such a count then aborts the reading team again.

## How this was tested

`libpackage.so` built from main f3139561f5 (the readers are unchanged up to main 466de7735f) with this change, loaded through `LIBRARY_PATH`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- The fuzzed package: `package list` and the fuzzing harness abort (signal 6, `std::bad_array_new_length` from `ParseStrings()`) before; after, `package list` prints "strings subsection description of package file TOC section is invalid (18446744073709551615 strings, ...)" and the harness reads on.
- The six seed files (packages with every kind of package info attribute, compressed and not, a system package, a package with only its info, a repository) read the same before and after (`package list` output identical).
- Fuzzing with the change: 360,000 inputs (campaign 1) and campaign 2 (6.12 million inputs: 20 × 300,000, 4 × 30,000 under the guarded heap) without a crash; about half the inputs parse.

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid, `libpackage.so` built with gcc2 and gcc 15 (x86) with this change (and the heap chunk count fix, a separate PR); the harness builds only with gcc 15:
- The fuzzed package: before, the x86 harness aborts (signal 6) and gcc2 `package list` fails with "Out of memory!"; after, both print the invalid-strings error.
- Seed listings with gcc2 `package list` are identical before and after; 180,000 inputs plus 10,000 under the guarded heap (x86) without a crash.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
