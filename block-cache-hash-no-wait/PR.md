Draft: the tests ran on an older base. Still to do: a check on current main, real hardware, and the final review.

## What this fixes

When memory is short, the low memory handler of a block cache removes unused blocks. That can shrink the cache's hash table, and the new table was allocated with plain `malloc()`, which waits for free memory. So the thread that should free memory waited for memory itself, with the cache locked. While it waits, no other low memory handler runs, and neither does the OOM killer. If nothing else frees enough pages, the system stops for good.

Found by reading the code. I haven't seen this hang happen.

## The change

The block and transaction tables are now allocated without waiting. If that fails, the table keeps its old size, and a later insertion or removal tries again. A table that couldn't grow still works, with longer chains.

Only the first tables of a new cache may still wait: nobody uses the cache yet, and creating it shouldn't fail just because memory is short at that moment.

This uses the same idea as #2232 for the vnode and mount tables. The two changes it relies on, #2183 and #2184, are on main.

It only covers resizing these tables. Other allocations with the cache locked can still wait, for example the one for a new block.

## Revert plan

Revert the commit. It only touches `block_cache.cpp`, with no setting, API or on-disk format involved, so there is nothing to clean up. After a revert, the low memory handler can wait for memory again when it resizes the table.

## How this was tested

All runs used BFS on a disk image, with 8,000 files written and compared in each of 8 rounds while a program kept nearly all memory in use (0 to 4 MB free).

- x86_64 (VirtualBox): three full runs with the change passed, with clean `checkfs` results. A fourth lost its ssh connection after round 3, when sshd crashed because memory was short. Here too, about three of four table allocations were made to fail.
- One earlier run with the change failed in round 4, because the test volume was unmounted by force during the round. The same failure, with the same wrong checksum, also came [without the change](https://github.com/Coldfirex/haiku-fixes/blob/main/block-cache-hash-no-wait/evidence/bfs-low-memory-10-without-same-failure.txt). #2351 (still open) fixes the cause.
- x86_gcc2h (Proxmox): one run each without and with the change passed, with clean `checkfs` results. For the test, 885 of 1,180 table allocations were made to fail. 295 resizes worked, 114 of them in the low resource manager's thread ([output](https://github.com/Coldfirex/haiku-fixes/blob/main/block-cache-hash-no-wait/evidence/bfs-low-memory-x86_gcc2h-fix.txt)).

Only forced failures were seen: no table allocation failed by itself in these runs.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
