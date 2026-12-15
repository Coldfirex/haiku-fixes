Title: bfs: don't map a file beyond its last block
Branch: bfs-file-map-unaligned

`bfs_get_file_map()` ends the last extent with the file's last block, so that preallocated blocks are left out. It rounded up the length from the offset to the end of the file, which is only right if the offset is at the start of a block. Otherwise the extent ended as many bytes after the last block as the offset was into its block.

The offset is unaligned after a file was cut to a size within a block: the kernel's file map then drops everything after the new size, and asks for the rest from there once the file grows again. The map now contained the first bytes of a block that the file did not own. When the file grew into its next block, and that was allocated elsewhere, the start of the block was written to the old place. Those bytes were lost, and another file's data could be overwritten.

Reading the file used the same map, so the data looked right until the volume was mounted again. `checkfs` reports no errors for such a volume.

The change rounds up the file size instead.

What I am unsure about: three of the six lost ranges I saw are as long as this explains (the old size modulo the block size, in the file that lost them). The other three are not, and I could not trace them; writes from another file are my guess. None of the six came back in the runs with this change.

## Found by / Other systems

- **Found by:** a stress test written for "bfs: keep the blocks of files in the double indirect range" (#1493): six files on a BFS volume, each operation appends 1-8 KiB, cuts up to 16 KiB or calls `fsync()`; every 10000 operations the volume is mounted again, every byte is compared and `checkfs` runs.
- **Standard:** POSIX `write()`: a later read of the file returns the data written.
- **Other systems:** Haiku has the same code, and so do the forks air/OS and R5OS (checked 2026-12-15).

## Revert plan

Revert the commit (one calculation in `kernel_interface.cpp`). Nothing depends on it; files that are cut within a block and grow again can then lose data.

## How this was tested

The same operations with and without this change. Both builds also had a fix for the double indirect range, because without one the unmodified nightly panics in this test before it gets that far.

| Machine | without | with this change |
|---|---|---|
| x86_64 VM, 2 KiB blocks | 1210 wrong bytes in 4 files at cycle 3, the same in 2 runs | 30 cycles, 0 wrong bytes |
| x86 gcc2 VM, 1 KiB blocks | 293 wrong bytes at cycle 11, the same in 2 runs | 30 cycles, 0 wrong bytes |

With files kept small, the unmodified nightly (hrev60072+2732, built 2026-12-13) shows this bug alone. The same kernel, with and without only this change, 1 KiB blocks:

| Machine | nightly | nightly with only this change |
|---|---|---|
| x86 gcc2 VM | 455 wrong bytes at cycle 24, the same in 3 runs | 2 runs of 60 cycles, 0 wrong bytes |

With the change, on the x86 gcc2 VM:
- this change alone, files kept small, other random sequences: 60 cycles, 0 wrong bytes;
- other random sequences, 1, 2 and 4 KiB blocks: 360 cycles, 0 wrong bytes, `checkfs` clean;
- 18 hard resets during the writes, on a scratch disk: all 607 MB that `sync()` had written were right after the reset, `checkfs` clean.

Real hardware and x86_64, with current main's BFS and all 20 BFS fixes:
- laptop, USB disk, files kept small, 1 KiB blocks: the nightly has the same 455 wrong bytes at cycle 24; with the fixes 60 cycles, 0 wrong bytes;
- laptop, USB disk, larger files, 1, 2 and 4 KiB blocks: 90 cycles, 0 wrong bytes, `checkfs` clean;
- x86_64 VM, 1, 2 and 4 KiB blocks: 120 cycles, 0 wrong bytes; 13 hard resets, all 763 MB that `sync()` had written were right, `checkfs` clean.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)


