Truncating a file while another thread reads it through `mmap()` can hang both threads for good, and they can't be killed. On BFS the thread in `ftruncate()` also holds the lock of the journal, so everything that writes to the volume hangs too. This makes the truncation go on without waiting for the page fault.

## What changes

- **When it happens:** a page fault on a mapped file that is not cached puts a busy page into the file's cache and asks the file system to read it. To read, the file system locks the node. A thread in `ftruncate()` already holds that lock and waits in `VMCache::Resize()` for the busy page.
- **The fix:** the file cache has the same problem with its own reads and writes, and marks its pages with `busy_io`. `VMCache::Resize()` then takes such a page out of the cache without waiting, and the one doing the I/O frees it. `fault_get_page()` now does the same for pages of files, and then tries the fault again.
- **Unlinked files:** discarding the pages of an unlinked file doesn't wait for the fault's page anymore either. The fault therefore holds a reference to the store (the vnode) while it reads.
- **Page reservation:** every new attempt can take one more page from the reservation made at the start, so `vm_soft_fault()` fills it up again before it retries.
- **New test:** `mmap_truncate_test` reads a mapped file from several threads while it is truncated and extended, and checks what they read. It reports a hang after 20 seconds. Only its `-s` mode, with a file that is not cached, shows the hang on main: see below.

The fix in `fault_get_page()` is ported from [air/OS](https://github.com/airos-works/haiku/commit/20b999f9bec5c928404f09f3408380730963db0a). The reference to the store and the test are new. Upstream Haiku has the same problem.

## Known limits

This covers the page fault only. Other places that wait for a busy page are unchanged.

## Revert plan

Revert the commit. Nothing else depends on it, and nothing on disk and no interface changes. The hang comes back.

## How this was tested

Before is main d3639d9006 and after is the same with this change. The virtual machines run on a real server.

| | Before | After |
|---|---|---|
| `mmap_truncate_test -s`, file not cached, x86_64 (4 CPUs) | hangs after 63 truncations, in the first second | passes, 509 truncations |
| `mmap_truncate_test -s`, file not cached, x86_gcc2h (2 CPUs) | hangs after 73 truncations, in the first second | passes, 509 truncations |
| `mmap_truncate_test 60` | passes on both | passes: 3 x 2 minutes on both, no wrong value read |

- **Why it hangs:** in the kernel debugger, the thread in `ftruncate()` held the node's lock and waited in `VMCache::_FreePageRange()` for a page with `busy` set and `busy_io` not set. All six readers were in `vm_soft_fault()`, waiting in `bfs_io()` for the node's lock.
- **Deleted files:** in a separate test, 600 mapped files on BFS and 600 on ext2 were deleted and unmapped while they were read. A build that counts it took at least 1024 pages away from a page fault during the read, on x86_64 and on x86_gcc2h. No panics and no wrong values.
- **Load:** 20 minutes of stress-ng (mmap, fork, fault, hdd, msync, madvise) on x86_64 and on x86_gcc2h: nothing failed. `mmapaddr` was started too, but it gives up after half a second, also without this change, so it doesn't count. checkfs found no errors afterwards.
- **Real hardware:** laptop with an i7-7700HQ and an NVMe disk, x86_64, with the change on main bec45c8f90. `-s` and 3 x 40 seconds of truncating (131,589 truncations) passed, and so did 5 x 1 minute of stress-ng. The disk there is fast: the new path ran only 4 to 7 times, so the virtual machines are the real test of it. The hang wasn't tried on the laptop without this change.

Not tested: arm64 and riscv64. Refilling the page reservation was not seen to happen in any run; that part is checked by reading only.


Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
