ext2: don't keep the new size of a growing write that fell short

A write that grows an ext2 file can return fewer bytes than asked for, and the file still gets the full new size. The part that was never written then reads whatever its newly allocated blocks held before, which can be data from deleted files. Any user can trigger it, and no race is needed: a write from a buffer whose second half is not mapped is enough. This is the same bug #1852 fixes for BFS.

Why: `Inode::WriteAt()` sets the new size and writes the inode back before it copies the data into the file cache. When the copy ends early (part of the user buffer is not mapped, or a signal ends the wait for the modified page quota), `file_cache_write()` returns `B_OK` with the bytes it did copy, and the transaction commits the full size. On a failed copy the caller aborts the transaction, which reloads the inode with its old size (`Inode::TransactionDone()`), but the file cache and file map keep the new size. `WriteAt()` also ignored the result of zeroing the gap before the write, and `ext2_write_stat()` ignored it when `ftruncate()` grows a file.

The change sets the size back to the end of what was written, or to the old size on an error, in the same transaction. A failed zero fill now fails the write (and the `ftruncate()`) and takes the size back. When growing the file fails, the file cache and map size are put back too.

## Dependencies and related changes

- Independent of other PRs, and it applies to main on its own. To test it, the test fills the volume first, and on main that panics the kernel (`ASSERT FAILED (DataStream.cpp:125): block != 0`, in the page writer): `Inode::_EnlargeDataStream()` ignores `Enlarge()`'s `ENOSPC` and sets the full size anyway. #905 (not mine) already fixes that by checking the result, so the tests below ran on main + #905.
- Not in this PR: ext2 has no lock like BFS's `fGapLock`, so readers can see the new size while the data copy runs (`fLock` is dropped for `file_cache_write()`). That window is unchanged.

## Found by / Standard / Other systems

- Found by reading ext2 after #1852, as its sibling; tested with `bfsleak` (from #1852, made unbuffered here): fill the free space with a known byte and delete it, then A) 20 writes of 512 KiB from a buffer whose second half is unmapped, B) 10 `ftruncate()` to 256 MiB under a 20 ms interval timer, C) 10 writes of 256 MiB under the same timer. After each: the size must equal what the call reported, and no byte may be the fill byte.
- POSIX `write()`: on a partial write the file offset and size advance only by the bytes written. Linux (`generic_perform_write()`, `i_size` updated after the copy in `generic_write_end()`), FreeBSD (`ext2_write()` truncates back to the old size on an error with `IO_UNIT`, as UFS does) never expose unwritten blocks past the written end.
- Haiku has the same code; so do air/OS and R5OS.

## Revert plan

Revert the commit; nothing on disk changes format. Short growing writes then again keep the full size, and the unwritten part again shows old disk contents.

## How this was tested

Kernel and `ext2` built from main f3caf70166 + #905 (a5d5642a6c), with and without this commit; md5 of the loaded kernel and `ext2` checked after each reboot; a fresh 1 GiB ext2 volume for each run (e2fsprogs 1.47.3 `mke2fs -t ext2`), `e2fsck -fn` after.

| | main + #905 | with this commit |
|---|---|---|
| x86_64 VM (VirtualBox, nightly hrev60072+3596 built 2026-12-22), scratch disk | `bfsleak` BAD 21: A 20 of 20 keep 512 KiB for 256 KiB written, the tail is the deleted fill data; B one `ftruncate()` holds 148 MB of it | BAD 0; interrupted `ftruncate()` returns `EINTR` with the old size; one short write in C reported correctly |
| Real hardware (Dell XPS 15 9560, NVMe; image file on the BFS system volume with `diskimage`) | `bfsleak` BAD 1 (A: 512 KiB size for 256 KiB written) | BAD 0 |
| Same laptop, stress-ng `--hdd 2 --hdd-opts sync,wr-seq,rd-seq --verify -t 120s` | passed | passed |
| x86 gcc2 hybrid VM (32-bit; Proxmox, nightly hrev60072+3596 built 2026-12-22; image file made by `mke2fs` on x86_64, as e2fsprogs has no 32-bit `mke2fs` package) | `bfsleak` BAD 21: A 20 of 20 as above; one `ftruncate()` holds 7 MB of the fill data | BAD 0 |
| `e2fsck -fn` after each x86_64 run | exit 0 | exit 0 |

`e2fsck` noted "Free blocks count wrong" (the superblock summary) after every run, with and without this commit. No KDL, panic or assertion in any run.

Normal writes are unaffected: the new code runs only when the copy returned fewer bytes than asked for, or an error.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
