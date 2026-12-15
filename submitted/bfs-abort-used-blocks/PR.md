Title: bfs: restore the count of used blocks when a transaction aborts
Branch: bfs-abort-used-blocks

BFS keeps the number of used blocks in the super block (`used_blocks`). The block allocator changes it whenever it allocates or frees blocks, but the super block is not in the block cache. When a transaction is aborted, the block cache brings back the bitmap blocks it changed; the count stays as it was. So:
- after an aborted transaction that freed blocks, the volume counts fewer used blocks than the bitmap has: `df` shows space that is not there;
- after one that allocated blocks, it counts more: `Inode::_GrowStream()` refuses to grow a file with `B_DEVICE_FULL` once the count says the volume is full, although the bitmap has room.

The error adds up with every such abort until the next mount, which counts the bitmap again. `checkfs` shows it as a huge "blocks could be freed" figure (the negative difference printed unsigned).

The change remembers the count when a transaction or sub transaction starts (`Journal::Lock()`), and puts it back when that transaction is aborted (`Journal::Unlock()`). Blocks are only allocated and freed inside a transaction, which holds the journal lock, so nothing else changes the count in between. A transaction that only joins the one already running saves nothing and restores nothing.

## Found by / Other systems

- **Found by:** `stress-ng --filerace 2` (stress-ng 0.21.04) on a scratch BFS volume, followed by `checkfs -c`: after 60 s, `18446744073709549919 blocks could be freed`, i.e. the count 1697 blocks below the bitmap (757 to 3562 over four runs). filerace makes many operations fail half way (unlink of a name another process just renamed, and so on), and each failure aborts its transaction.
- **Other systems:** ext4 and XFS keep their free-space counts in journalled per-group (per-AG) headers and compute the totals at mount. Neither rolls back a failed transaction and carries on: ext4 aborts the journal, XFS shuts the file system down. BFS does go on after an abort, so its count in memory has to follow the rollback. Haiku has the same code as RenkuOS.

## Revert plan

Revert the commit. Nothing depends on it; the count then drifts again with aborted transactions until the next mount.

## How this was tested

- A copy that fills a fresh 4 MB volume with 1 KiB blocks (`bfs_shell` with AddressSanitizer), on current main: the volume then reports 4000 used blocks, the bitmap has 4047. With only this change, the two match.
- Before "don't commit half updated indices when the disk is full" was merged, filerace showed it in the running kernel too (above). On current main it does not any more, with or without this change (x86 gcc2 VM, 3 runs of 90 s each, 4 GB disk); filling that disk from 4 writers, 24 cycles each, does not show it either. So the failed copy above is the case that is left that I know of.
- 120 cycles of random appends, cuts and `fsync()`, and 12 hard resets during writes, on the x86 gcc2 VM with all BFS fixes: no errors.

- x86_64, current main with all 20 BFS fixes: 120 such cycles and 13 hard resets on a VM and 150 cycles on a laptop's USB disk, no errors. Filling the VM's disk from 4 writers, 24 cycles: the counts were right each time. These runs show that the change does no harm; they do not show the bug without it.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)

