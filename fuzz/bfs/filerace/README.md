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
