Calling fsync() on a file on a FAT volume while another program writes to the same file can hang both programs for good, and then everything else that needs that file.

_dosfs_fsync() read-locked the node and then called file_cache_sync(). Each write that starts goes through dosfs_io(), which read-locks the same node again. If another thread asks for the write lock in between (dosfs_write(), dosfs_wstat(), dosfs_unlink(), ...), the second read lock queues behind that writer, and the writer waits for the first read lock. The comment in the kernel's _rw_lock_read_lock() warns about this case.

The fix writes the file cache back before taking the node lock. dosfs_io() locks the node for each write itself, so the cluster lookup is still protected. The FAT and the directory entry are flushed afterwards, under the lock, in the same order as before. Two callers, dosfs_wstat() and dosfs_release_vnode(), hold the write lock, but only on a volume mounted with op sync; there the calling thread does the writes itself and may read-lock again.

Upstream Haiku, R5OS and air/OS have the same code. BFS already syncs the file cache without holding the inode lock.

## Known limits
- Data that another thread adds to the file while fsync() runs may or may not be on disk when it returns, as before.

## Revert plan
One commit, in _dosfs_fsync() in src/add-ons/kernel/file_systems/fat/kernel_interface.cpp; nothing else depends on it. git revert brings back the old order, and with it the deadlock. No on-disk format or interface change.

## How this was tested
New test program (syncrace): 6 programs write to and fsync the same 4 files on a 600 MB FAT32 image and are killed at random. Kernel and FAT driver are checked by md5 before each run.
- x86_64 VM (build 4859 with the FAT driver from main): everything stopped within the first second. The kernel debugger shows one thread in _dosfs_fsync() -> file_cache_sync() -> dosfs_io() waiting for its second read lock, and another in dosfs_write() waiting for the write lock.
- x86_64 VM, the same build with only this change: ran the full 15 minutes with 2731 kills, all files had the right contents and could be read after mounting again.
- 32-bit VM (x86_gcc2), with only this change: a similar test that also resizes files ran its full 15 minutes with 1048 kills, and all files had the right contents.
- The deadlock was also seen earlier on both architectures with stress-ng --filerace, with the same stacks.

Still to do before this is ready: syncrace before and after on 32-bit, and a run on real hardware.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
