# vfs: free a removed node's pages before the file system removes it

## Problem

Writes to a disk can stop for good under load, with the system still running.
A writer waits in `ModifiedPageQueue::WaitIfOverQuota()` (no timeout) while it
holds a file system lock, and the pages that keep the quota full can never be
written or freed:

- syslog_daemon holds the BFS journal lock of /boot in `bfs_write()` and waits
  for the modified page quota of the disk;
- the vnode undertaker waits for that journal in `bfs_remove_vnode()`;
- most modified pages of the disk belong to deleted files. The page writer
  cannot get a reference to a busy node (`get_vnode()` returns `B_BUSY`, and
  prints "vnode N is busy!" every time: 1.3 million lines in 5 minutes), and
  the pages are freed only with the node's cache, after `remove_vnode()`.

In the kernel debugger, two deleted files held 230752 of 233384 modified pages
(98.9 %).

## Fix

Discard the pages of a removed node:

- in `dec_vnode_ref_count()`, when the last reference goes and the node is
  queued for the vnode undertaker;
- in `free_vnode()`, before the file system's `remove_vnode()` hook, for the
  nodes that are freed directly.

The first is needed because the undertaker frees one node at a time: while it
waits in `bfs_remove_vnode()`, the nodes queued behind it would keep their
pages in the quota. With only the second (an earlier version of this change),
the soak below still hung the same way.

The pages are freed without being written today, too: BFS truncates the node
to 0 in `remove_vnode()` (`Inode::Free()` -> `SetFileSize(0)` ->
`VMCache::Resize(0)`), which frees them through the same
`VMCache::_FreePageRange()`, but inside the transaction. This change does it
earlier, and with no file system lock held. Threads that drop a vnode
reference already must not hold the cache lock (cf. `VMCache::RemoveArea()`),
and `Discard()` waits only for pages being read in, which needs a reference.

## Found by

A 6 x 300 s write soak (stress-ng revio, filerace, hdd, dentry/rename/unlink,
mmap, vm, plus file copies) on a scratch disk and on /boot. Stock main hangs
within 5 minutes on x86_64; a kernel debugger session shows the cycle above.

## Standard

None. This is internal kernel behaviour.

## Other systems

- Haiku has the same code and the same quota, and no fix for it.
- Linux: when the last reference to an unlinked inode goes, the file system's
  `evict_inode()` drops the page cache (`truncate_inode_pages_final()`)
  before it frees the blocks; `evict()` does it itself when there is no such
  hook. Dirty pages of a deleted file are dropped, not written.
- FreeBSD: `ufs_inactive()` truncates an unlinked file to 0 (`ffs_truncate()`),
  which invalidates its buffers and pages before the inode is freed.

## Revert plan

Revert the one commit. It touches only `src/system/kernel/fs/vfs.cpp`;
nothing else depends on it. After a revert, the hang above can come back.

## How this was tested

The soak above, with kernel and bfs built from main and from this change in
the same tree. Each build was installed as the haiku package; the md5 of the
kernel and of bfs in /boot/system was checked against the build before each
run.

- VM, x86_64 (SSD), main 1bc93cc89c: hang after 5 minutes, with the cycle
  above in the kernel debugger.
- VM, x86_64, an earlier version of this change (`free_vnode()` only): hang
  after 5 minutes, twice; the page writer spins on several busy /boot nodes.
- VM, x86_64, this change: 6 phases in 33 minutes, 1248 copies, 0 bad,
  0 "is busy" lines, 0 panics; `checkfs -c` of the scratch disk clean.
- Laptop, x86_64 (NVMe /boot, USB disk), this change: 6 phases in 33
  minutes, 514 copies, 0 bad, 0 "is busy" lines, 0 panics; `checkfs -c` of
  the USB disk clean. The "could be freed" count of /boot was back to its
  value from before the soak after a restart.
- VM, x86_64, main + #1656 + this change: 1300 copies, 0 bad, 0 panics;
  `checkfs -c` of the scratch disk 0/0/0; /boot the same before the soak,
  after it, and after a restart.
- VM, x86_gcc2 (spinning disk), main 1bc93cc89c: hang after 30 minutes,
  with the same cycle: `cp` holds the /boot journal lock in
  `WaitIfOverQuota()`, and the vnode undertaker waits for it.
- VM, x86_gcc2, this change: 6 phases in 31 minutes, 608 copies, 0 bad,
  0 "is busy" lines, 0 panics; `checkfs -c` of the scratch disk 0/0/0. The
  "could be freed" count of /boot was 536164 just before the soak, 536260
  after it, and 536164 again after a restart.

On both architectures revio fills the 4 GiB scratch disk at times and then
fails with "No space left on device". This change frees pages, not blocks.
On main the soak hangs before it gets that far, so there is no run to compare.
In one earlier x86_gcc2 run, `cp` also got "No space left on device" 6 times,
and those 6 copies are counted as bad (short files). In that run the soak
came right after a main run that hung and had to be reset.

## Known limits

- `WaitIfOverQuota()` still has no timeout. Other ways to fill the quota with
  pages that cannot be written are not covered by this change.
