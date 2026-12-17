BFS keeps the number of used blocks in the super block (`used_blocks`). The block allocator changes it whenever it allocates or frees blocks, but the super block is not in the block cache. When a transaction is aborted, the block cache brings back the bitmap blocks it changed; the count stays as it was. So:
- after an aborted transaction that freed blocks, the volume counts fewer used blocks than the bitmap has: `df` shows space that is not there;
- after one that allocated blocks, it counts more: `Inode::_GrowStream()` refuses to grow a file with `B_DEVICE_FULL` once the count says the volume is full, although the bitmap has room.

The error adds up with every such abort until the next mount, which counts the bitmap again. `checkfs` shows it as a huge "blocks could be freed" figure (the negative difference printed unsigned).

The change remembers the count when a transaction or sub transaction first changes it, and puts it back when that transaction is aborted. A transaction that only joins the one already running saves nothing and restores nothing.

## Update after review (2026-12-16)

The review was right: the sentence "nothing else changes the count in between" was wrong. After mounting, `BlockAllocator::_Initialize()` corrects the count without the journal lock, so a transaction that started before that and was aborted later brought the wrong count back.

Now the block allocator itself remembers the count, when a transaction first changes it, and puts it back when that transaction is aborted. Both happen with the allocator locked. The PR is still a single commit, replaced by this version.

- Forced on x86_64, with delays added for the test: a transaction that spans the correction after mounting and is then aborted. Before: the count goes back to 1000, which is wrong. Now: 18922, which is right, and `checkfs` is clean. Not forced on x86 gcc2.
- The fixes of this review round for #1495, #1496, #1502, #1504, #1506, #1511 and #1512 in one build: `stress-ng` filerace, dir, rename, xattr (which ended at once), dentry and metamix on a 4 GB volume with 2 KiB blocks, two runs of up to 60 s each, `checkfs -c` after every run. x86 gcc2 VM: 12 of 12 checks without a complaint. x86_64 VM: 24 of 24 (the series twice, on main 3e9fde9135), and 40 further runs of filerace, also without a complaint.
- An earlier x86_64 series stopped giving output in or after its second filerace run, until a time limit of 25 minutes ended it. No debugger output was taken, so the cause is not known; it did not happen again in the runs above.
- Each of these PRs also builds alone without warnings (x86_64, bfs of main c95e3026c6).
- Hard resets under the same kind of load: afterwards there are files that cannot be opened, on the x86 gcc2 VM with unchanged BFS as well as with these fixes; on x86_64 only the fixes were tested, with the same result. That is a separate problem which this PR does not change. The earlier results below ("no lost or doubly used blocks" after hard resets) do not cover it.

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
