bfs: don't keep the new size of a growing write that fell short

A write that grows a BFS file can return fewer bytes than asked for, and the file still gets the full new size. The part that was never written then reads whatever its newly allocated blocks held before, which can be data from another user's deleted files. Any user can trigger it, and no race is needed: a write from a buffer whose second half is not mapped is enough.

Why: `Inode::WriteAt()` sets the new size and writes the inode back before it copies the data into the file cache. When the copy ends early (part of the user buffer is not mapped, or a signal ends the wait for the modified page quota), `file_cache_write()` returns `B_OK` with the bytes it did copy, and the transaction commits the full size. On a failed copy the caller aborts the transaction, but `WriteAt()` has already released `fGapLock`, so readers can see the new size until then. Separately, `bfs_write_stat()` ignored the result of `FillGapWithZeros()` when `ftruncate()` grows a file.

The change sets the size back to the end of what was written (to the old size on an error), in the same transaction and while `fGapLock` still keeps the other writers and readers out. `bfs_write_stat()` now fails when the zero fill fails, and the aborted transaction takes the size back.

Thanks to Akakor (@12akakor), who found and reported this while reviewing #1658, and to the perf-scaling work that found the same bug independently and wrote the `fatgap`, `fatwr` and `fatow` reproducers used below.

## Dependencies and related changes

- Stacked on #1495: taking the size back frees blocks in an aborted transaction, and without #1495 the allocation groups' in-memory counts are not restored on abort (seen as `ASSERT` in `AllocationGroup::Free`, BlockAllocator.cpp:484).
- #1772 (file cache: don't leave old disk data in a file that grows) is related: without it, a large `ftruncate()` under a frequent timer returns `EINTR`; with this commit the size then correctly goes back to the old one.
- Not in this PR: when `file_cache_write()` fails part way, `WriteAt()` still returns the error rather than a POSIX partial write with the bytes written. That is a separate behaviour change for a follow-up.

## Found by / Standard / Other systems

- Found by Akakor's `bfsleak` (appends from a half-unmapped buffer onto a volume whose free space was filled with a known byte) and perf-scaling's `fatwr` (half-unmapped append, and 16 MiB appends under a 20 ms interval timer).
- POSIX `write()`: on a partial write the file offset and size advance only by the bytes written. Linux (`generic_perform_write()`, `i_size` updated after the copy in `generic_write_end()`), FreeBSD (UFS `ffs_write()` truncates back to the old size on an error with `IO_UNIT`) and ext4/XFS never expose unwritten blocks past the written end.
- Haiku has the same code.

## Revert plan

Revert the commit; nothing on disk changes format. Short growing writes then again keep the full size, and the unwritten part again shows old disk contents.

## How this was tested

x86_64 VM (QEMU/KVM on Proxmox VE 9.3, 4 GiB SATA scratch disk; free space filled with a known byte before each tool), stack = main 41e3a916cf + #1495 + #1657 + #1772, kernel and file systems built from it; md5 of every loaded file checked after each reboot; `checkfs -c` after every tool, all output kept.

| | base (stack) | with this commit |
|---|---|---|
| `fatwr` B, append from a half-unmapped buffer, 3 rounds x 2 runs | WRONG 6 of 6 (write returns 1 MiB, size 2 MiB) | OK 6 of 6 |
| `fatwr` A, 16 MiB appends under a 20 ms timer, 10 rounds x 2 runs | WRONG in 1 and 2 rounds (size above the bytes reported, up to 61 MB of old data) | OK 20 of 20 (2-15 EINTR and 2-12 short writes per round, size = reported, 0 old bytes) |
| `bfsleak`, 2 runs | 22 BAD each | 0 BAD |
| `fatgap` 10 rounds, `fatow` 3 rounds, stress-ng `--revio 2` 2 x 2 min | OK, passed | OK, passed |
| `checkfs -c` after every tool | exit 0 | exit 0 |

x86 gcc2 hybrid VM (32-bit; the same stack built on the VM, 2 runs each): base `fatwr` B WRONG 6 of 6, `fatwr` A WRONG in 1 round, `bfsleak` 21 and 20 BAD; with this commit `fatwr` B OK 6 of 6, `fatwr` A OK 10 of 10, `bfsleak` 0 BAD. `fatgap`, `fatow` and stress-ng `--revio` passed and `checkfs -c` exited 0 after every tool in all runs.

Real hardware (Dell XPS 15 9560, NVMe; the same x86_64 kernel and base/fix `bfs` as on the VM, 2 runs each, scratch = a 4 GiB image file on the NVMe BFS volume registered with `diskimage`): base `fatwr` B WRONG 6 of 6, `fatwr` A WRONG in 2 rounds, `bfsleak` 21 BAD in both runs; with this commit `fatwr` B OK 6 of 6, `fatwr` A OK 10 of 10, `bfsleak` 0 BAD. `fatgap`, `fatow` and stress-ng `--revio` passed and `checkfs -c` exited 0 after every tool in all runs (24 of 24); no BFS errors, panics or asserts in the syslog.

Normal writes are unaffected: the new code runs only when the copy returned fewer bytes than asked for, or an error.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
