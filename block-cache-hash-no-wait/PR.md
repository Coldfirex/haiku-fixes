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

All runs used BFS on a disk image, with 8,000 files written and compared in each of 8 rounds while a program kept nearly all memory in use. A test-only patch made about three of four table allocations fail, except where noted.

With this change on current main (2b1ab1a2f1):

- **Real hardware:** Dell XPS 15 9560 (8 CPUs, 32 GB, NVMe, x86_64), also with #2434, 2 to 12 MB free. All 8 rounds passed [as it is](https://github.com/Coldfirex/haiku-fixes/blob/main/block-cache-hash-no-wait/evidence/bfs-low-memory-laptop-with.txt), and again with [1,299 of 1,732 allocations made to fail](https://github.com/Coldfirex/haiku-fixes/blob/main/block-cache-hash-no-wait/evidence/bfs-low-memory-laptop-with-forced-failures.txt). Of the 433 resizes that worked, 158 were in the low resource manager's thread. `ls` failed a few times with "General system error" while memory was used up; I haven't compared that with a build without the change. 10 minutes of stress-ng (hdd, iomix, io, vm) passed as well.
- **x86_gcc2h (Proxmox):** 0 to 3 MB free. All 8 rounds passed [without](https://github.com/Coldfirex/haiku-fixes/blob/main/block-cache-hash-no-wait/evidence/bfs-low-memory-x86_gcc2h-current-main-without.txt) and [with](https://github.com/Coldfirex/haiku-fixes/blob/main/block-cache-hash-no-wait/evidence/bfs-low-memory-x86_gcc2h-current-main-with-forced-failures.txt) the change. 870 of 1,160 allocations were made to fail, and 290 resizes worked, 111 of them in the low resource manager's thread.
- **x86_64 (VirtualBox):** 0 to 4 MB free. All 8 rounds passed once [without](https://github.com/Coldfirex/haiku-fixes/blob/main/block-cache-hash-no-wait/evidence/bfs-low-memory-x86_64-current-main-without.txt) the change and three times with it ([1](https://github.com/Coldfirex/haiku-fixes/blob/main/block-cache-hash-no-wait/evidence/bfs-low-memory-x86_64-current-main-with-1.txt), [2](https://github.com/Coldfirex/haiku-fixes/blob/main/block-cache-hash-no-wait/evidence/bfs-low-memory-x86_64-current-main-with-2.txt), [3](https://github.com/Coldfirex/haiku-fixes/blob/main/block-cache-hash-no-wait/evidence/bfs-low-memory-x86_64-current-main-with-3.txt)). In each run with it, about 890 of 1,190 allocations were made to fail and 297 to 299 resizes worked, 113 to 116 of them in the low resource manager's thread. After the third run, the VM's shutdown didn't finish within 3 minutes and I switched it off. I have no log of that, so I don't know the cause. The shutdowns after the first two runs were normal.

`checkfs` found no errors after any of these runs, and nothing panicked.

Earlier runs on an older main, with 0 to 4 MB free:

- x86_64 (VirtualBox): three full runs with the change passed, with clean `checkfs` results. A fourth lost its ssh connection after round 3, when sshd crashed because memory was short.
- One earlier run with the change failed in round 4, because the test volume was unmounted by force during the round. The same failure, with the same wrong checksum, also came [without the change](https://github.com/Coldfirex/haiku-fixes/blob/main/block-cache-hash-no-wait/evidence/bfs-low-memory-10-without-same-failure.txt). #2351 (still open) fixes the cause.
- x86_gcc2h (Proxmox): one run each without and with the change passed, with clean `checkfs` results. 885 of 1,180 table allocations were made to fail. 295 resizes worked, 114 of them in the low resource manager's thread ([output](https://github.com/Coldfirex/haiku-fixes/blob/main/block-cache-hash-no-wait/evidence/bfs-low-memory-x86_gcc2h-fix.txt)).

Only forced failures were seen: no table allocation failed by itself in these runs. The change also makes no difference that the test can see: the runs on x86_gcc2h passed without it, too. They show that failed resizes do no harm.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
