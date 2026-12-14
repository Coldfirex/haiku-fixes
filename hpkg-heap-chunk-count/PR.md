Title: package: count heap chunks in 64 bits
Branch: hpkg-heap-chunk-count

The readers of package (`.hpkg`) and repository (`.hpkr`) files parse data from outside: pkgman reads repository files downloaded from the network; the `package` tool, `BPackageInfo`, Installer and HaikuDepot read packages a user downloads; and package_daemon reads every package put into a packages folder. packagefs and the boot loader build the same heap reader. Found by fuzzing `BPackageReader`, `BPackageInfo::ReadFromPackageFile()` and `BRepositoryReader` with mutated real packages, on 32-bit.

`PackageFileHeapReader::Init()` computed the number of heap chunks from the uncompressed heap size in the header, a uint64, and stored it in an `ssize_t`. On 32-bit a large size was cut down: with an uncompressed size of 2^63 the count became 0 and `Init()` returned `B_OK` with no chunk offsets; with 2^55 + 0x8951 it became 1. The checks of the chunk size table were made against the cut-down count and passed, and reading the TOC then indexed the chunk offsets past their end. On a 32-bit system, `package list` crashes on such a package, and so does package_daemon (a system server) when the package is put into `~/config/packages`. On 64-bit, `size + kChunkSize - 1` wrapped for a size near 2^64: the count became 0 and such a package was read instead of refused.

Now the count is computed in 64 bits without wrapping, and a count that does not fit is refused. That limit is far above any real package (16 TiB uncompressed on 32-bit); on 64-bit, bigger sizes are still refused by the chunk size table check, as before.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. On 32-bit, such a package then crashes the reading team again, package_daemon included.

## How this was tested

`libpackage.so` built from main f3139561f5 (the heap reader is unchanged up to main 466de7735f) with this change (and the string count fix, a separate PR), loaded through `LIBRARY_PATH`.

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid, `libpackage.so` built with gcc2 and with gcc 15 (x86); the fuzzing harness builds only with gcc 15:
- Three fuzzed packages (uncompressed heap sizes 2^63, 2^55 + 0x8951, 2^59 + 0x8951): before, the x86 harness and gcc2 `package list` crash (segment violation in `ReadAndDecompressChunk()`); after, `package list` prints "Invalid uncompressed heap size (...)" and the harness reads on.
- One of them copied into `~/config/packages` on the stock system: package_daemon crashed (segment violation in `ReadAndDecompressChunk()`, from `BPackageInfo::ReadFromPackageFile()`).
- With the change: the six seed files list the same as before (gcc2 `package list`); 180,000 fuzzed inputs plus 10,000 under the guarded heap (x86) without a crash.

**x86_64**, RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number; package revision 18), `libpackage.so` built with this change:
- The three packages above are refused before and after (the chunk size table check catches them on 64-bit).
- The first one with its uncompressed heap size set to 2^64 - 1: before, it is read (the chunk count wrapped to 0); after, it is refused.
- The five seed packages list the same as before; 600,000 fuzzed inputs plus 10,000 under the guarded heap without a crash.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
