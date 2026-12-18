# bfs-index-stale-entry

BFS: after a crash while a file was open, its size/last_modified index entries stay behind the inode for good.
TODO entry "BFS: size/last_modified index behind the inode after a crash" (claimed by perf-scaling 2026-12-17).

## Cause (code reading, main f975fabb3d)
The indices are updated in bfs_free_cookie() with Inode::OldSize()/OldLastModified() (memory). A growing write commits the new
size to the inode at once. After a crash with the file open, the inode on disk is ahead; after replay fOldSize = Size() (new),
so the next update removes the new value: B_ENTRY_NOT_FOUND, INFORM "Could not find value in index", and the entry under the
old value stays. RemoveSize() at deletion has the same problem, which leaves an entry for a removed inode.

## Fix (branch bfs-index-stale-entry, e85b9df6b9 on main f975fabb3d, Index.cpp/.h +41)
For "size" and "last_modified" only: when the old key is not found, walk the index and remove the entry whose value is the inode ID
(Index::_RemoveByValue()). Costs one walk of the index, only in that case.

## Duplicate check, 2026-12-17
RenkuOS PRs (searched "Could not find value in index", "index stale size last_modified"): none; #1494 (mine, open) is about
indexing a node removed while closing, another bug. Haiku master: same INFORM, no fallback. air/OS, R5OS: no fallback.

## Test plan
Scratch BFS volume, file in the size index with size S, open it, grow it, sync, hard reset while open. After replay:
query size==S finds the file (stale). Append and close: without the fix the stale entry stays (query still finds it);
with it, query size==S finds nothing and size==<new> finds the file. Both architectures; checkfs -c after.

## VM 108 (x86_64, SSD), 2026-12-17: the fix removes the stale entry, stock keeps it
bfsidx.sh: bfs built from perf-main 4641666a1f (the source of the 2914 package; bfs from current main needs
block_cache_set_num_blocks, which that kernel lacks: a first try panicked "did not find any boot partitions")
with and without the fix (cherry-pick 32d9535ef6, same diff), packed into the 2914 package with only bfs
replaced, md5 checked after the restart. Per round: new BFS volume, file of 1234 bytes closed, reopened, grown by
200000 bytes, synced, kept open; hard reset; after the replay query size==1234 and size==<new>, append 1000
bytes and close, query again.
- fix, 2 of 2 rounds: after the crash size==1234 still finds f (the inode is ahead of the index, expected);
  after the close size==1234 is empty and size==202234 finds f. Syslog: "Could not find value in index",
  then "Removing stale index entry of inode 524291" for size and last_modified.
- stock, 2 of 2 rounds: after the close f is found by BOTH size==1234 and size==202234: the stale entry stays.
Not yet: checkfs (this run ran it after the unmount, which checkfs does not support; a rerun with checkfs on
the mounted volume is running), x86 gcc2 VM 109.
Evidence: evidence/run1-108-*.txt (syslog lines in them are cumulative across rounds), bfsidx.sh, bfsidx-remote.sh.

## VM 108 rerun with checkfs on the mounted volume, 2026-12-17: same result
fix 2 of 2: stale entry gone after the close; stock 2 of 2: f found by both size==1234 and size==202234.
checkfs -c exit 0 and a clean report (0/0/0, 8 nodes, 4 indices) for all four, stock included: checkfs does not
check index contents, so it cannot see the stale entry. Evidence: evidence/run2-108-*.txt.
Next: x86 gcc2 (VM 109), then REVIEW.md, PR.md.
