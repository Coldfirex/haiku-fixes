# vfs: the vnode table is resized with a waiting malloc() under sVnodeLock

Branch vnode-table-no-wait (4892487ed9 + 30e64d77ad, local), owner perf-scaling. Not tested yet.

- Found 2026-12-25 on VM 108 (x86_64, main bac79fed01 + #2056 r1) under stress-ng vm 60% + FAT revio/hdd/dentry: permanent
  freeze, both CPUs idle, 133 free pages, 388251 modified pages.
- Circle: low resource manager (12) holds sVnodeLock (write) in free_vnode() -> sVnodeTable->Remove() -> _Resize() ->
  malloc() -> reserve_pages(); scsi notifiers 50 (FAT) and 53 (BFS) wait for sVnodeLock (read) in put_vnode_async(), so no
  write finishes and no page is freed. Disassembly: free_vnode()+0x2ab is the malloc() of the shrink (count < size * 50/256).
- Not caused by #2056: none of its code is in the circle. #2056 r2 ran the same load for 8 parts without a freeze (one run).
- Fix: VnodeTableAllocator, malloc_etc(HEAP_DONT_WAIT_FOR_MEMORY). A failed resize keeps the old table (Insert() and Remove()
  ignore the result), tried again at the next insertion or removal. HEAP_DONT_LOCK_KERNEL_SPACE is not used: with it a table
  over 64 KiB could never be allocated.
- Commit 1 (header): BOpenHashTable::HashTable left out the Allocator, so iterators of such a table did not compile (first
  build failed on it). Default-allocator tables are the same type as before.
- Siblings: swap hash table is fine (allocates with its lock dropped). Block cache: hash.Remove() in RemoveUnusedBlocks()
  also shrinks with a waiting malloc(), under the cache lock, but writes that are already started finish without that lock, so
  this circle does not close there; writes that need metadata could still wait. Not changed here, own follow-up.
- Duplicate check: main, Haiku, air/OS and R5OS have the same typedef; no open RenkuOS PR touches it (pr-watch, 2026-12-25).
- Tests queued: vnt-108.sh (x86_64) and vnt-109.sh (32-bit): #2056 r2 without/with the fix, 2 runs each, 25 rounds of vnode
  churn + memory filling + BFS and FAT writers; on a freeze KDL records the lock holder.

## vnt-108 run (x86_64, 2026-12-26): base1 is not comparable
base1 stopped after 22 polls, but not from this deadlock: it was the FAT panic of fat-null-file-cache (762428 pages free). The load
of the later runs (fix1, base2, fix2) is BFS only with vm 95% (was: + FAT writers, vm 85%). Compare base2 with fix1/fix2 only.
