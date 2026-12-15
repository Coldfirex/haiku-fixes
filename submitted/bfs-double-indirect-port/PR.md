Title: bfs: keep the blocks of files in the double indirect range
Branch: bfs-double-indirect-port

A file uses the double indirect range once it has more block runs than the direct and indirect ranges hold (1036 with 2 KiB blocks). A file appended to in small pieces next to other files gets there soon. Three bugs there:

- `_FreeStaticStreamArray()` only set `max_double_indirect_range` for a run it kept. If the new size is at the start of a run, no run is kept, and the stream went on claiming the freed runs. The next append then allocated nothing: `write()` succeeded, but writing back the pages failed with `B_BAD_DATA`, and the data was lost. Unmounting could then panic with `acquire_vnode(): node wasn't used!` (#1361 is about that panic).
- It cleared the pointer to a second level array without freeing the blocks of the array.
- `_GrowStream()` shortens the first run that enters the range if it is not a multiple of the range's run length (1 and 2 KiB blocks), but never added the shortened run to the stream. Its blocks were lost, and the write failed.

`NeedsTrimming()` now rounds to the run length of the range as well, so that closing a file does not start a transaction with nothing to trim.

Files that were already damaged are not repaired, and `checkfs` does not report them.

This is a port of air/OS commit cff4bc8ce5 by jmgasper (MIT), without its test program.

What I am unsure about: whether `checkfs` should report files whose size goes past their blocks. It does not now, and this change leaves that alone.

## Found by / Other systems

- **Found by:** a program that appends to one file while others take the blocks in between, written to test a change of the VFS; the kernel logged 63100 "PageWriteWrapper: Failed to write page ... Bad data" in one run. The third bug was found by air/OS.
- **Standard:** POSIX `write()`: a later read of the file returns the data written.
- **Other systems:** air/OS fixed this on 2026-11-27, and R5OS ported it. Haiku has the same code as RenkuOS.

## Revert plan

Revert the commit (`Inode.cpp` only). Nothing depends on it; fragmented files can then lose data again. The format on disk does not change.

## How this was tested

| Test | RenkuOS nightly hrev60072+2732, built 2026-12-13 | with this change |
|---|---|---|
| six files, random appends, cuts and `fsync()`, 10000 operations per cycle (x86_64 VM, 2 KiB blocks) | "Bad data" write errors and a panic at unmount in cycle 3 | 40 cycles, every byte right after mounting again, `checkfs` clean |
| the same, x86 gcc2 VM, 1, 2 and 4 KiB blocks | not run | 120 cycles, every byte right after mounting again, `checkfs` clean |
| the same, x86_64 VM, 1 and 4 KiB blocks | not run | 80 cycles, every byte right, `checkfs` clean |
| the same, laptop (x86_64), USB disk, 1, 2 and 4 KiB blocks | not run | 90 cycles, every byte right, `checkfs` clean; 82 of them had files in the double indirect range |
| 13 hard resets during the writes, scratch disk (x86_64 VM) | not run | all 763 MB that `sync()` had written were right, `checkfs` clean |
| one 20 MB file on a volume with only small holes, 2 KiB blocks (x86 gcc2 VM) | `write()` fails at 9764864 bytes with "File too large", panic at unmount | 20971520 bytes written and equal, `checkfs` clean |
| 18 hard resets during the writes, scratch disk (x86 gcc2 VM) | not run | all 607 MB that `sync()` had written were right, `checkfs` clean |

The builds with this change also had "bfs: don't map a file beyond its last block" (#1492), without which the first test finds that bug.

The x86_64 runs used current main's BFS (ee10160f62) with all 20 BFS fixes.

8 of the 18 resets on the x86 gcc2 VM had files in the double indirect range.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)

