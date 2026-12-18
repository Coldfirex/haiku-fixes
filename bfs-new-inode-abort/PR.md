<!-- DRAFT, not posted. Only open item: perf-scaling's quota-deadlock PR
number (#YYYY), cited for the soak. #1572: one known conflict, resolution in
STATUS. Opens after the user's OK (not approved yet). -->
bfs: remove a new inode when its transaction is aborted

Creating a file, symlink or attribute on a full BFS volume can panic the kernel:

    PANIC: transaction 2 aborted, inode 0x... still around!

`Inode::Create()` publishes the new inode's vnode, but its caller can still fail afterwards in the same transaction: the second `Create()` in `Inode::CreateAttribute()`, the `WriteAt()` in `Inode::WriteAttribute()` and `_MakeSpaceForSmallData()`, `file_cache_disable()` or `Transaction::Done()` in `bfs_create()`, and the `WriteAt()` of a long link in `bfs_create_symlink()`. The abort reverts the inode's block and its directory entry, but the vnode stayed, and `InodeAllocator`'s transaction listener panicked in the block notifier thread. A full disk is enough to get there; a read or write error on a removed USB disk too.

The change:

- `InodeAllocator::Keep()` marks the inode as created in this transaction (only when it has a vnode).
- On abort, `Inode::TransactionDone()`, which `Journal::Unlock()` calls right after the block cache abort, marks such an inode not in use, sets `INODE_DONT_FREE_SPACE` (the abort already gave its blocks back) and calls `remove_vnode()`. When the last reference goes, `bfs_remove_vnode()` only deletes the object. The flag is cleared at the end of every transaction.
- The listener and its panic are removed. The work is not done in the notifier thread on purpose: hooks run there with the block cache lock held.
- Two reference leaks on error paths are fixed, so that the removed vnode really goes away: `bfs_create()` kept the reference from `Inode::Create()` when it failed afterwards (the VFS takes it over only on success), and `Inode::WriteAttribute()` did not release the attribute when reading its own inode block failed.

This goes together with #1495 (bfs: restore the used block count and the groups on abort): with this PR alone the panic is gone, but `checkfs -c` still finds 0 to 5 blocks "could be freed" after each round of the test below; with both, none.

## Found by / Standard / Other systems

- **Found by:** a USB stick pulled during `cp -r` onto it, with the BFS I/O-error fixes of ours that are not merged yet. Plain main panics the same way on a full disk, without USB (test below).
- **Standard:** POSIX lists `ENOSPC` as a normal error of `open()` with `O_CREAT`, `symlink()` and `mkdir()`; the call fails, and the system goes on.
- **Other systems:** Haiku has the same code as RenkuOS here. Linux file systems keep a new inode marked `I_NEW` until the directory entry is in place; on a failure before that they drop it with `discard_new_inode()`/`iput()`, so nobody else can find it.

## Revert plan

Revert the commit; nothing depends on it, and nothing on disk changes its format. A failed create after `Inode::Create()` then panics again on abort.

## How this was tested

On the x86_64 VM (SSD-backed) and a laptop, with main 1bc93cc89c plus this commit (kernel and BFS built from the same tree; the md5 of the loaded BFS add-on was checked after each reboot, and `nm` showed the old listener gone).

- **Full disk, attributes and symlinks:** an 8 MiB BFS image (block size 1024) on /boot, filled with one file, then 400 creates (`touch` plus a small and a big attribute, every third a 900-byte symlink) until the volume is full; `checkfs -c` and unmount; 20 rounds with a slightly bigger fill each time.
  - Before (build 2732): panic in round 1 with the message above.
  - After: 20 of 20 rounds, 326 to 368 creates failed with `ENOSPC` per round, no panic, `checkfs -c` exit status 0, 0 blocks not allocated and 0 already set every round; "could be freed" 0 to 5 per round, which alan-be's PR removes (with both: 0 in all 20 rounds).
- **Many aborted transactions:** alan-be's group test, a nearly full 4 GiB scratch disk (block size 2048) with 4 parallel writers and deleters plus a filler, 6 rounds, with both PRs and a test-only check of the allocation groups after each abort: 9500 aborts, 0 bad checks, no panic, `checkfs -c` 0/0/0.
- **USB pull:** with the BFS I/O-error fixes (unmerged), 5 rounds of pulling the stick during `cp -r`: before, a panic in round 5 of an earlier run; after, all 5 cleaned up, no panic, the boot disk intact.
- **Soak:** 6 x 300 s of `stress-ng` (revio, filerace, hdd, dentry, rename, unlink) and copies on the scratch disk and /boot together, with the I/O-error fixes: 950 copies, all good, no panic, contents the same after a remount, `checkfs -c` 0/0/0. On plain main the soak hangs in a page writer deadlock that main already has (a removed vnode's pages fill the modified-page quota), unrelated to this change. With this PR, alan-be's and perf-scaling's fix for that deadlock (#YYYY) on main 1bc93cc89c: 1300 copies, all good, no panic, contents the same after a remount, `checkfs -c` of the scratch disk without an error; on /boot the same counters before the soak, right after it and after a restart.
- **Real hardware (laptop, x86_64, the image on a USB disk), same test:** 20 of 20 rounds, no panic, the same `checkfs -c` counters as on the VMs; with #1495 too, 0 in every counter in all 20 rounds.
- **x86 (gcc2) VM, same test:** before (build 2732), the same panic in round 1; after, 20 of 20 rounds, no panic, `checkfs -c` exit status 0 with 0 not allocated and 0 already set; "could be freed" 0 to 5, as on x86_64.

## Known limits

- An inode created and then removed in the same aborted transaction is handled the same way (removed); if #1572 is merged first, its unremove in `TransactionDone()` must come before this one, so that the removal wins.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
