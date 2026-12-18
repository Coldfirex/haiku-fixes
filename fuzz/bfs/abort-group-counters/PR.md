<!-- DRAFT, not posted. Update of the open PR #1495: new title and body, the
branch bfs-abort-used-blocks replaced by one commit (squash of 055e91541a +
6ffef4edfc on current main; patch-id e39eac72b835, the same as the tested
ec97eb2a9b + 70064ddd03). Open before posting: the user's OK. -->
bfs: restore the used block count and the groups on abort

The block allocator keeps two kinds of numbers outside the block cache: the count of used blocks in the super block (`used_blocks`), and for each allocation group the number of free blocks, the first free block and the largest free range. When a transaction is aborted, the block cache brings back the bitmap blocks it changed, but these numbers stayed as they were. So after an aborted transaction that freed blocks, the volume and the group counted those blocks as free although the bitmap has them in use. After one that allocated blocks, it was the other way round. The error added up with every abort until the next mount counted the bitmap again.

What that does:

- `df` is off, and `Inode::_GrowStream()` refuses to grow a file with `B_DEVICE_FULL` once the count says the volume is full, although the bitmap has room.
- `checkfs -c` reports blocks that "could be freed", or a huge figure when the difference is negative (printed unsigned).
- A group that is full but counted as not full is scanned by `AllocateBlocks()`, which finds nothing and stores a largest free range of length 0 as valid. Freeing a run at the start of that group then fails the assertion in `AllocationGroup::Free()` (`BlockAllocator.cpp:484`). This panic was seen on the x86 VM under file system load: group 11 counted 73 free blocks while full, and 6 groups of the volume were off by 4 to 145 blocks.

The change:

- The first time a transaction changes a group, `AllocationGroup::SaveState()` remembers the group's info. The count of used blocks is remembered at the same time. Both happen with the allocator locked.
- `BlockAllocator::TransactionAborted()`, called by `Journal::Unlock()` right after the block cache abort, puts the count and the remembered groups back.
- `BlockAllocator::TransactionStarted()`, called whenever the journal starts a transaction or sub transaction in the block cache, forgets what was remembered. An abort cannot go back further than that either.
- The count is saved at the first change, not when the transaction starts. A transaction that started while the allocator was still counting the blocks after mounting therefore cannot put a stale count back. That was the review's blocker on the first version of this PR.
- Only the owner of the journal lock changes the list of remembered groups. The lock order is journal, then allocator, as elsewhere.

## Update (2026-12-18)

This PR now also restores the allocation group info: the same bug, in the numbers next to the count. The single commit replaces the earlier one. The used-block part moved to the same place as the group info, so the whole change is in one commit.

## Found by / Other systems

- **Found by:**
  - `stress-ng --filerace 2` (stress-ng 0.21.04) on a scratch BFS volume, followed by `checkfs -c`: the count was 757 to 3562 blocks too low after 60 s.
  - The assertion panic above: `stress-ng` revio + filerace on /boot and on a scratch disk, plus copies, on the x86 VM.
  - A full disk: filling a small volume until `ENOSPC` (test below) leaves 0 to 5 blocks "could be freed" per round on main.
- **Other systems:**
  - ext4 and XFS keep their free-space counts in journalled per-group (per-AG) headers and compute the totals at mount.
  - Neither rolls back a failed transaction and carries on: ext4 aborts the journal, XFS shuts the file system down. BFS does go on after an abort, so what it keeps in memory has to follow the rollback.
  - Haiku has the same code as RenkuOS.

## Revert plan

Revert the commit. Nothing depends on it and nothing on disk changes. The counts then drift again with every aborted transaction until the next mount, and the assertion in `AllocationGroup::Free()` can fire again.

## How this was tested

The kernel and BFS were built from the same tree. The md5 of the loaded kernel and BFS add-on was checked after each restart.

- **Full disk (x86_64 VM, SSD-backed):** an 8 MiB BFS image (block size 1024) filled with one file, then 400 creates (`touch` with a small and a big attribute, every third a 900-byte symlink) until `ENOSPC`, `checkfs -c` and unmount, 20 rounds. This was run with #1656 (bfs: remove a new inode when its transaction is aborted), because plain main panics in round 1 for that other reason.
  - Main 1bc93cc89c + #1656: "could be freed" 3, 0, 5, 3, 1, 3, 0, 5, 0, 4, 0, 0, 1, 0, 4, 0, 1, 4, 1, 4.
  - + this commit: 0 not allocated, 0 already set, 0 could be freed in all 20 rounds; no panic.
- **Full disk (laptop, x86_64, real hardware), same test with the image on a USB disk:**
  - Main 1bc93cc89c + #1656: "could be freed" 3, 0, 5, 3, 1, 3, 0, 5, 0, 4, 0, 0, 1, 0, 4, 0, 1, 4, 1, 4 (the same as on the VM).
  - + this commit: `checkfs -c` exit status 0 with 0 not allocated, 0 already set and 0 could be freed in all 20 rounds; no panic.
- **Full disk (x86 gcc2 VM, spinning disk), same test:**
  - Main 1bc93cc89c + #1656: the same "could be freed" sequence as on x86_64 (main alone panics in round 1).
  - + this commit: `checkfs -c` exit status 0 with 0/0/0 in all 20 rounds; no panic.
- **Group check after every abort (x86_64 VM):** a test-only check compared every group with the bitmap after each abort. The load was a nearly full 4 GiB scratch disk (block size 2048), 4 parallel writers and deleters plus a filler, 6 rounds: 9500 aborts, 0 differences, `checkfs -c` 0/0/0.
- **Soak (x86_64 VM):** this commit, #1656 and #1657 (vfs: free a removed node's pages before the file system removes it, which main needs for this soak to run past 5 minutes) on main 1bc93cc89c. 6 x 300 s of `stress-ng` (revio, filerace, hdd, dentry/rename/unlink/dir/link, mmap, vm) on a scratch disk and /boot together, with copies checked by md5. Results: 1300 copies, 0 bad, no panic, contents the same after a remount, `checkfs -c` of the scratch disk 0/0/0. On /boot, the same counters before the soak, right after it and after a restart.
- **The earlier version of the group part (x86 gcc2 VM):** under the load that had panicked, 394767 aborts in about 15 minutes with no full group counted as not full and no panic. Without the fix the first such group came after 350560 aborts.
- **The used-block part alone, earlier:** the `bfs_shell` copy that fills a 4 MB volume (count 4000, bitmap 4047 before; equal after), and the filerace runs, hard resets and fill cycles listed in the first version of this PR.

## Known limits

- When writing the log fails, the abort also undoes earlier transactions that were batched into the same block cache transaction. The info of their groups is then not brought back. That path needs the BFS I/O-error work, which restores the same numbers in its own way. Whichever of the two is merged first, the other drops its copy when rebased.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
