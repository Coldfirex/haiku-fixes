block_cache: finish a block's read when it fails, too

When the block cache reads a block from the disk, it marks the block as being read and counts it. If the read failed, it removed the block, but left the count as it was and did not wake the threads waiting for that block:

- unmounting the volume hung forever, because `block_cache_delete()` waits until no block is being read;
- other threads that wanted the same block at that moment hung forever, too.

One unreadable metadata block is enough. Now the block is unmarked in both cases. Waiting threads must not look at the block after a failed read, as it has been freed, so `wait_for_busy_reading_block()` waits only once; its only caller looks the block up again anyway.

## Found by / Standard / Other systems

- **Found by:** a test that cuts an image file while the BFS volume in it is in use. The kernel debugger showed `unmount` waiting in `block_cache_delete()`, with 116 blocks counted as being read and no read going on.
- **Standard:** POSIX `read()`: an I/O error is reported as -1 with `errno` `EIO`; nothing allows it to block the caller or the volume.
- **Other systems:** Haiku, air/OS and R5OS have the same code as RenkuOS here. Linux ends a failed buffer read the same way as a good one (`end_buffer_read_sync()` unlocks the buffer and wakes its waiters, which then see that it is not up to date).

## Revert plan

Revert the commit; nothing depends on it. After a failed read, the volume can then not be unmounted again.

## How this was tested

On main 3b4ee74337, two VMs (x86_64, x86 gcc2), and on a laptop (see Soak). `block_cache.cpp` has not changed on main since then; this branch is the same commit on main f975fabb3d.

- **A volume in an image file that is cut while in use**, 10 rounds a run: without the fix, unmount hung in round 3 of every run (2 of 2 on x86, 2 of 2 on x86_64); with it, 10 of 10 rounds in 1 run on x86 and 3 runs on x86_64, `checkfs -c` without an error. (Earlier main, 535b0729ea.)
- **Eight threads that need the same unreadable block**: a directory of 20000 names, eight lookups at once in one B+tree node whose read fails. A test-only delay of 0.5 s after the failed read makes sure they all wait. Without the fix: 1 of 8 came back, unmount hung, on both. With it: 8 of 8 came back with an error and the volume unmounted, 3 of 3 rounds on both. Each thread reads the block again itself.
- **A real read error from the driver**: a second NVMe disk in QEMU (blkdebug) that fails every read of that block, no test delay, x86_64. Without the fix: 2 of 8 still hung after 60 s and unmount did not finish. With it: 8 of 8 back within 2 s, other names in that directory still found, unmount fine, 3 of 3 rounds.
- **Soak**: this commit, unchanged, was part of the builds that passed 30 minutes of `stress-ng` and copies with checksums for #1572: both VMs, and real hardware (laptop, NVMe boot disk, 2 TB USB disk with BFS: 364 copies, none bad, no panic, `checkfs -c` without an error). No read failed there, so that only shows that normal use still works.

## Known limits

- Each waiting thread tries the read again itself, one after the other. With a disk that takes long to report an error, the last one waits for all of them.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
