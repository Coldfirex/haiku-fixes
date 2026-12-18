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
