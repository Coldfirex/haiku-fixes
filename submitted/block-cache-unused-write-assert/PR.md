# block_cache: do not drop the lock to reuse or free an unused block (RenkuOS/Source#1933)

Under memory pressure, a FAT volume can panic the kernel within a minute: `ASSERT FAILED (block_cache.cpp:1164): block->CanBeWritten()` in `BlockWriter::Add()`. Other signs of the same bug: `ASSERT FAILED (block_cache.cpp:2126): !block->unused` in `put_cached_block()`, a page fault at 0x8 in `block_cache::_GetUnusedBlock()`, and a slab panic for a freed `cached_block` that was written after it was freed.

The cause: caches without transactions, like FAT's, can have dirty blocks on the unused list. `_GetUnusedBlock()` and `RemoveUnusedBlocks()` write such a block while they walk that list, and `BlockWriter` drops the cache lock during the write. Meanwhile another thread can find the block in the hash and use it, and the list can change under the iterator. Afterwards the block was taken off the list a second time and reused or freed, although someone was using it: one block then has two owners, and the second `put` finds it already on the unused list. Also, `NewBlock()` calls both, and its callers look the block number up before and insert the new block after it. While the lock is dropped, another thread can insert a block for the same number, and the cache then holds two blocks for one disk block. And `_GetUnusedBlock()` reused blocks that were still being read or written.

Now `_GetUnusedBlock()` takes only clean blocks that are not busy, and never drops the lock. `RemoveUnusedBlocks()` writes dirty blocks only for the two callers that hold nothing else across the call: the low memory handler and the block writer thread. Both wrote them before, too. To write a block, it takes the block off the unused list and holds a reference meanwhile. Afterwards it puts the block back like any other block, and starts the walk again.

## Found by / Standard / Other systems

Found in FAT soaks with stress-ng on a 4 GiB FAT32 scratch disk. Reproduced on the 32-bit VM within 1 minute with stress-ng `revio` 2 on the FAT disk and `revio` 2 on /boot at the same time. The kernel debugger showed stress-ng in `open(O_CREAT)` → `msdosfs_lookup_ino` → `bread` → `block_cache_get_writable` → `NewBlock` → `_GetUnusedBlock` → `BlockWriter::WriteBlock`.

No standard applies. Haiku master has the same code; its block cache changes of 2026-12-18 are about failed reads (#1592 here), not this. air/OS and R5OS have the same code.

## Revert plan

One commit, one file (src/system/kernel/cache/block_cache.cpp): `git revert` it. No on-disk format or ABI change, and no merged change depends on it.

## How this was tested

All runs below are on current main (2b56b8905f, with #1593, #1615 and #1657 merged); the branch is that commit rebased onto 2ee28948ca (#1760 merged since, other hunks of the same file; the diff is the same), built for x86_64 at that head. In each A/B, BFS and FAT are the same binaries in both builds; only the kernel differs.

**FAT, 32-bit (the bug).** x86_gcc2 VM, 2 CPUs. stress-ng `revio` 2 on a FAT32 scratch disk for 10 min, then `revio` 2 on the FAT disk and on /boot at the same time for 10 min.

| | without this change | with it |
|---|---|---|
| x86_gcc2 | 2 of 2 panicked within 1 min (`CanBeWritten()` once, `!block->unused` in `put_cached_block()` once) | 0 of 2, to the end (21 and 19 min) |

**No regression on x86_64 and on real hardware.** A BFS soak: 4 x 300 s phases of stress-ng (filerace, hdd, dentry/rename/unlink, mmap) on a BFS scratch disk and on /boot at the same time, plus file copies.
- QEMU x86_64 VM, 3 runs with this change: 2 to the end; run 3 hung in the I/O notifier deadlock that #1875 fixes (an I/O scheduler notifier frees a vnode and waits for the BFS journal). Main without this change hung the same way in 1 of 3 runs.
- Dell XPS 15 9560 (NVMe /boot, USB 2 TB disk with an 8 GiB BFS partition), 2 runs with this change: both to the end, no panic.
- Earlier, on 2026-12-20, the same laptop ran the FAT `revio` load with this change (FAT32 partition on the USB disk) to the end.

`checkfs -c` found no damage on /boot and the scratch disk before and after every run, and after every reset. FAT's `revio` sometimes ended with `ftruncate` failing (EINTR at the timeout, ENOSPC on the small FAT disk) on both kernels: a separate FAT issue. On the laptop, 29 file copies failed with "No space left on device" on the 8 GiB scratch partition.

Earlier runs on older main with #1593 and #1615 applied, before they merged: 32-bit 1 of 1 panicked within 1 min without this change, 0 of 2 with it (38 min); x86_64 0 of 2 either way.

## Known limits

- If allocating a new block fails and every unused block is dirty or busy, `NewBlock()` now returns NULL, as it already did when the unused list was empty. FAT turns that into EIO. Before, it wrote a block with the lock dropped, which is the bug.
- After each write, `RemoveUnusedBlocks()` starts the walk over, so it passes busy blocks at the head of the list again. One call does no more writes than there were unused blocks when it started.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
