Calling fsync() on a file on a FAT volume while another program writes to, resizes or removes the same file can hang both programs for good, and then everything else that needs that file.

_dosfs_fsync() read-locked the node and then called file_cache_sync(). Each write that starts goes through dosfs_io() or dosfs_write_pages(), which read-lock the same node again. If another thread asks for the write lock in between (dosfs_write(), dosfs_wstat(), dosfs_unlink(), ...), the second read lock queues behind that writer, and the writer waits for the first read lock. The comment in the kernel's _rw_lock_read_lock() warns about this case.

**First commit:** write the file cache back before taking the node lock. The hooks lock the node for each write themselves, so the cluster lookup is still protected. The FAT and the directory entry are flushed afterwards, under the lock, in the same order as before. Two callers, dosfs_wstat() and dosfs_release_vnode(), hold the write lock, but only on a volume mounted with op sync; there the calling thread does the writes itself and may read-lock again.

**Second commit:** on a volume mounted with op sync, fsync() could fail with B_BAD_VALUE if another program cut the file at that moment, because some of the pages to write were then behind its new end. From reading the code, main can do that too, but there the test for it runs into the deadlock first. The first commit makes it easier to hit. dosfs_write_pages() now reports a short write there, as do_iterative_fd_io() does on volumes without op sync. vn_fsync_buf() still gets the error, on every volume: it repeats until no page is left, and would not stop on a short write.

Upstream Haiku, R5OS and air/OS have the same code in _dosfs_fsync(). BFS already syncs the file cache without holding the inode lock.

## Known limits
- Data that another thread adds to the file while fsync() runs may or may not be on disk when it returns, as before.

## Revert plan
Two commits, both only in src/add-ons/kernel/file_systems/fat/kernel_interface.cpp; nothing else depends on them. Revert both, the second one first. Reverting only the second brings back the wrong fsync() error on op sync volumes. Reverting the first brings back the deadlock. No on-disk format or interface change.

## How this was tested
Two new test programs on a 600 MB FAT32 image. Kernel and FAT driver are checked by md5 before each run. The VMs run build hrev60072+4859 with the FAT driver from main ("before") or with this change.

- **syncrace:** 6 programs write to and fsync the same 4 files and are killed at random. At the end, the contents of all files are checked. In the 32-bit runs with both commits, the md5 of every file is also compared before and after mounting the volume again.
- **cutsync:** one program writes to a file, one cuts it to 0 and two call fsync(), with and without op sync. It counts the fsync() calls that fail; on a good disk, none may.

| Test | Version | x86_64 VM | x86_gcc2h VM |
|---|---|---|---|
| syncrace | main | hung in the first second | hung after 1 s |
| syncrace | first commit | 900 s, 2731 kills, contents right | 900 s, 2763 kills, contents right |
| syncrace | both commits | 600 s, 1808 kills, contents right | 600 s, 1843 kills, contents right |
| syncrace, op sync | both commits | 600 s, 1820 kills, contents right | 600 s, 1838 kills, contents right |
| cutsync, op sync | main | hung (same deadlock) | hung |
| cutsync, op sync | first commit | 7 of 52398 fsync() calls failed (B_BAD_VALUE) | 9 of 65279 failed (B_BAD_VALUE) |
| cutsync, op sync | both commits | 0 of 96311 failed | 0 of 160246 failed |
| cutsync | both commits | 0 of 29677 failed | 0 of 34770 failed |

No panics in any run with the change.

The kernel debugger shows the deadlock on both architectures: one thread in _dosfs_fsync() -> file_cache_sync() waits for its second read lock, and another in dosfs_write() or dosfs_wstat() waits for the write lock. It was also seen earlier on both with stress-ng --filerace.

**Real hardware:** a laptop (x86_64, 32 GB, image file on its NVMe drive) with both commits, on build hrev60072+4281 plus #2056 and the file cache part of #1772. #2056 is needed because main has another FAT deadlock when memory is short.
- syncrace, 900 s: 2927 kills, contents right.
- cutsync with op sync, 300 s: 0 of 588381 fsync() calls failed.
- 6 programs that create, read back and remove files: 5 minutes with normal memory, then twice 10 minutes with only 1 to 4 MB of memory free at the lowest point. No wrong contents; all 5352 files left were right, also after mounting again. fsck.fat on Linux finds no errors on that volume (FAT16, the default for this size).
- No panics. checkfs of the BFS boot volume found no used blocks marked as free; its old count of blocks that could be freed is the same as before the test.

The case where vn_fsync_buf() needs the error was checked by reading only: it needs pages behind the end of the file while memory is short, and I did not force that.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
