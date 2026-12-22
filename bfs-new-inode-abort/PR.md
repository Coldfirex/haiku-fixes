Title: bfs: remove a new inode when its transaction is aborted

Creating a file, symlink or attribute on a full BFS volume can panic the kernel:

    PANIC: transaction 2 aborted, inode 0x... still around!

`Inode::Create()` publishes the new inode's vnode, but its caller can still fail afterwards in the same transaction: the second `Create()` in `Inode::CreateAttribute()`, the `WriteAt()` in `Inode::WriteAttribute()` and `_MakeSpaceForSmallData()`, `file_cache_disable()` or `Transaction::Done()` in `bfs_create()`, `Transaction::Done()` in `bfs_create_special_node()`, and the `WriteAt()` of a long link in `bfs_create_symlink()`. The abort reverts the inode's block and its directory entry, but the vnode stayed, and `InodeAllocator`'s transaction listener panicked in the block notifier thread. A full disk is enough to get there; a read or write error on a removed USB disk too.

The change:

- `InodeAllocator::Keep()` marks the inode as created in this transaction (only when it has a vnode).
- On abort, `Inode::TransactionDone()`, which `Journal::Unlock()` calls right after the block cache abort, marks such an inode not in use, sets `INODE_DONT_FREE_SPACE` (the abort already gave its blocks back) and calls `remove_vnode()`. It does not read such an inode back from disk (the block may hold anything after the abort): it empties the inode's data stream and sets the file cache and file map size to 0, so that a page writer waiting for the inode lock can't write through runs the abort already freed. When the last reference goes, `bfs_remove_vnode()` only deletes the object. The flag is cleared at the end of every transaction.
- The listener and its panic are removed. The work is not done in the notifier thread on purpose: hooks run there with the block cache lock held.
- Three reference leaks on error paths are fixed, so that the removed vnode really goes away: `bfs_create()` and `bfs_create_special_node()` kept the reference from `Inode::Create()` when they failed afterwards (the VFS takes it over only on success), and `Inode::WriteAttribute()` did not release the attribute when reading its own inode block failed.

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
- **Soak:** 6 x 300 s of `stress-ng` (revio, filerace, hdd, dentry, rename, unlink) and copies on the scratch disk and /boot together, with the I/O-error fixes: 950 copies, all good, no panic, contents the same after a remount, `checkfs -c` 0/0/0. On plain main the soak hangs in a page writer deadlock that main already has (a removed vnode's pages fill the modified-page quota), unrelated to this change. With this PR, alan-be's and perf-scaling's fix for that deadlock (#1657) on main 1bc93cc89c: 1300 copies, all good, no panic, contents the same after a remount, `checkfs -c` of the scratch disk without an error; on /boot the same counters before the soak, right after it and after a restart.
- **Real hardware (laptop, x86_64, the image on a USB disk), same test:** 20 of 20 rounds, no panic, the same `checkfs -c` counters as on the VMs; with #1495 too, 0 in every counter in all 20 rounds.
- **x86 (gcc2) VM, same test:** before (build 2732), the same panic in round 1; after, 20 of 20 rounds, no panic, `checkfs -c` exit status 0 with 0 not allocated and 0 already set; "could be freed" 0 to 5, as on x86_64.
- **Review changes (special node reference, no read-back on abort), x86_64:** the VM above, `main` 4e920a21cf with this commit, kernel and BFS built from the same tree (md5 checked at the loaded path).
  - The full-disk test with every fifth create a `mkfifo`: 20 of 20 rounds, 207 to 235 created and 309 to 364 failed per round, no panic, `checkfs -c` exit status 0 every round, 0 not allocated and 0 already set; "could be freed" 0 to 5 (#1495's part). A trace build showed the new-inode abort path taken 18 times in 20 rounds.
  - A full disk makes `Inode::Create()` itself fail, so the `Transaction::Done()` failure in `bfs_create_special_node()` was forced with a test-only change: every third FIFO create returns `B_IO_ERROR` instead of calling `Done()`. 5 rounds of 60 `mkfifo` on a fresh 8 MiB image: with the previous version of this PR, the leaked reference keeps the aborted FIFO's vnode, and the volume can't be unmounted ("fs_unmount(): inode 791 is still referenced", the first injected one). With this version, 5 of 5 rounds: 40 created, 20 failed with an I/O error, 40 entries also after a remount, `checkfs -c` exit status 0, unmount OK, no panic.
- **Review changes, x86 (gcc2) VM:** stock build 3092 with only the kernel and BFS replaced, built from `main` 4e920a21cf with this commit: the same `mkfifo` full-disk test, 20 of 20 rounds, no panic, `checkfs -c` exit status 0 every round, 0 not allocated and 0 already set; "could be freed" 0 to 5.

## Known limits

- An inode created and then removed in the same aborted transaction is handled the same way (removed); if #1572 is merged first, its unremove in `TransactionDone()` must come before this one, so that the removal wins.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)


