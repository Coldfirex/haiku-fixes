# block_cache: do not drop the lock to reuse or free an unused block

DRAFT, not posted: x86_64 and laptop runs on the newest main (with #1657) still to do after the 2026-12-23 base update (see STATUS.md).

Under memory pressure, a FAT volume can panic the kernel within a minute: `ASSERT FAILED (block_cache.cpp:1164): block->CanBeWritten()` in `BlockWriter::Add()`. Other signs of the same bug: `ASSERT FAILED (block_cache.cpp:2126): !block->unused` in `put_cached_block()`, a page fault at 0x8 in `block_cache::_GetUnusedBlock()`, and a slab panic for a freed `cached_block` that was written after it was freed.

The cause: caches without transactions, like FAT's, can have dirty blocks on the unused list. `_GetUnusedBlock()` and `RemoveUnusedBlocks()` write such a block while they walk that list, and `BlockWriter` drops the cache lock during the write. Meanwhile another thread can find the block in the hash and use it, and the list can change under the iterator. Afterwards the block was taken off the list a second time and reused or freed, although someone was using it: one block then has two owners, and the second `put` finds it already on the unused list. Also, `NewBlock()` calls both, and its callers look the block number up before and insert the new block after it. While the lock is dropped, another thread can insert a block for the same number, and the cache then holds two blocks for one disk block. And `_GetUnusedBlock()` reused blocks that were still being read or written.

Now `_GetUnusedBlock()` takes only clean blocks that are not busy, and never drops the lock. `RemoveUnusedBlocks()` writes dirty blocks only for the two callers that hold nothing else across the call: the low memory handler and the block writer thread. Both wrote them before, too. To write a block, it takes the block off the unused list and holds a reference meanwhile. Afterwards it puts the block back like any other block, and starts the walk again.

## Found by / Standard / Other systems

Found in FAT soaks with stress-ng on a 4 GiB FAT32 scratch disk. Reproduced on the 32-bit VM within 1 minute with stress-ng `revio` 2 on the FAT disk and `revio` 2 on /boot at the same time. The kernel debugger showed stress-ng in `open(O_CREAT)` → `msdosfs_lookup_ino` → `bread` → `block_cache_get_writable` → `NewBlock` → `_GetUnusedBlock` → `BlockWriter::WriteBlock`.

No standard applies. Haiku master has the same code; its block cache changes of 2026-12-18 are about failed reads (#1592 here), not this. air/OS and R5OS have the same code.

## Revert plan

One commit, one file (src/system/kernel/cache/block_cache.cpp): `git revert` it. No on-disk format or ABI change, and no merged change depends on it.

## How this was tested

On current main (2b56b8905f, 2026-12-23), x86_gcc2 VM, 2 CPUs, kernel, BFS and FAT built on the VM (BFS and FAT identical in both builds). Load: stress-ng `revio` 2 on a FAT32 scratch disk, then on the FAT disk and on /boot at the same time.

| | without this change | with it |
|---|---|---|
| x86_gcc2 (32-bit), current main | 2 of 2 panicked within 1 min (`CanBeWritten()` once, `!block->unused` once) | 0 of 2, 21 and 19 min |

Earlier runs, on older main with #1593 and #1615 applied (before they merged):

Base: main 5e6e94a9e7 with #1593 (page writer) and #1615 (FAT sync), which fix two deadlocks that the same load hits first. The only difference between the two kernels is this commit. Load: stress-ng `revio` 2 on the FAT disk for 10 min, then `revio` 2 on the FAT disk and on /boot for 10 min. VMs with 2 CPUs.

| | without this change | with it |
|---|---|---|
| x86_gcc2 (32-bit) | 1 of 1 panicked within 1 min | 0 of 2, 38 min |
| x86_64 | 0 of 2, 39 min | 0 of 2, 42 min |

`checkfs -c /boot` found no damage before every run and after the reset. FAT's `revio` sometimes ended with `ftruncate` failing (EINTR at the timeout, on both kernels; ENOSPC on the 32-bit FAT disk), which is a separate FAT issue.

Without #1593 and #1615, on main alone: 32-bit panicked within 1 min without this change, and with it ran until the #1593 deadlock (11 and 12 min).

TODO: x86_64 light FAT soak A/B; real hardware (laptop, FAT32 on a USB disk).

## Known limits

- If allocating a new block fails and every unused block is dirty or busy, `NewBlock()` now returns NULL, as it already did when the unused list was empty. FAT turns that into EIO. Before, it wrote a block with the lock dropped, which is the bug.
- After each write, `RemoveUnusedBlocks()` starts the walk over, so it passes busy blocks at the head of the list again. One call does no more writes than there were unused blocks when it started.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
