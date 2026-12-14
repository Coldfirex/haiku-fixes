# BFS under stress-ng --filerace (2026-12-14, VM 109)

Lead from perf-scaling: filerace fills the syslog with
`bfs: Could not find value in index "size"/"last_modified"`, also on the
2026-12-08 package without the #996 KDL. Reproduced on VM 109 (RenkuOS
nightly hrev60072+2732, built 2026-12-13, x86_gcc2) on a separate 1 GB BFS
image (ix.sh: diskimage, mkbfs -b 2048, stress-ng 0.21.04 --filerace 2,
temp path on the image, checkfs -c).

## Finding R: index entries for removed inodes (bfs-free-cookie-deleted)

dbg.diff logs every miss with the inode's state: all 158 misses in one run
were on inodes with INODE_DELETED set. bfs_free_cookie() checks
IsDeleted() under a read lock, drops it and starts its transaction; an
unlink in between (Inode::Remove()) has removed the size and last_modified
entries, so UpdateSize()/UpdateLastModified() miss the old key and insert a
new one for the removed inode, which stays in the index. Fix: check again
once the inode is locked in the transaction.

## Finding S: used_blocks not restored on abort (bfs-abort-used-blocks)

checkfs after every stock run: "18446744073709549919 blocks could be freed"
(the super block count 757-3562 blocks below the bitmap). BlockAllocator
keeps the count in the super block, outside the block cache; an aborted
transaction restores the bitmap but not the count. Fix: Transaction keeps
the count at (sub)transaction start, Journal::Unlock() puts it back on
abort. Supersedes the count part of bfs-grow-failure-count (branch 12):
with S, that branch is not needed (to decide before the PRs).

| run (60 s) | build | size miss | lm miss | checkfs could be freed |
|-----|-------|----|----|----|
| stock1 | stock | 300 | 309 | -1697 |
| dbg1 | stock + logging | 63 | 95 | -3562 |
| dbg2 | R + logging | 0 | 0 | -757 |
| dbg3 | R + S + logging | 0 | 0 | 0 (10 aborts restored 12-31 blocks each) |

3 x 120 s with R + S (+ logging, bfs 7bc1a9eb): 0 misses, checkfs 0 not
allocated, 0 already set, 0 could be freed; filerace passed; no panic.
VFS "vnode is busy!" (get_vnode with canWait=false) varied 0-803 per run, on
stock too: not BFS, passed to perf-scaling.

bfs_shell fix17 (VM 101, fix16 + R + S): regress same as stock, init 10/10,
replay of all campaigns no crash, rr and c12 checkfs clean.

Still to do: non-debug build on x86_64 + gcc2, soak, REVIEW.md.

## Laptop x86_64 (2026-12-14), non-debug build

Laptop (i7-7700HQ, NVMe), RenkuOS nightly hrev60072+2732 (built 2026-12-13),
image on /boot/home, 120 s runs. bfs from main df460eb581 + bfs-all19 (all
branches but 12, incl. R and S), md5 3a7e2316, installed as haiku rev 137.

| run | bfs | size miss | lm miss | checkfs could be freed |
|-----|-----|----|----|----|
| stockL-1 | stock e4be21fa | 401 | 448 | -20836 |
| fixL-1 | fixed | 0 | 0 | 0 |
| fixL-2 | fixed | 0 | 0 | 0 |
| fixL-3 | fixed | KDL: double fault (photos here) | | |

The double fault is a kernel stack overflow, not BFS (finding T): stress-ng's
fsync -> VMCache::WriteModified -> PageWriteTransfer::Schedule ->
vfs_write_pages -> do_iterative_fd_io, then ~20 rounds of vfs_vnode_io ->
synchronous_io -> SetStatusAndNotify -> IORequest::NotifyFinished ->
do_iterative_fd_io_iterate -> vfs_vnode_io, down to the disk image's devfs
FileDevice -> pwrite -> outer bfs_write -> NVMe, overflowing in
acquire_spinlock (20 KiB stack). A device without an io() hook completes
sub requests inline, and each completion schedules the next 8 file vecs on
the same stack: depth grows with the fragments of the request. Triggered by
the BFS-in-an-image-file setup; pre-existing, Haiku has the same code.
Further BFS runs go to real scratch disks instead.

Also on stock: 'bfs: inode at -2105623352 requested!' (negative vnode IDs,
14 in stockL-1, 0-6 per VM run): some caller asks for garbage IDs; passed to
perf-scaling (page writer / vnode cache).
