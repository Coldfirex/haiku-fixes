# vfs: don't wait for memory to resize the vnode and mount tables

## Summary

When memory was very low, the whole system could freeze for good. Nothing crashed: both CPUs were idle and nothing answered any more.

The low resource manager frees unused vnodes. `free_vnode()` removes each one from the vnode table with `sVnodeLock` write locked. When the table gets smaller, `BOpenHashTable::_Resize()` allocates the new one with `malloc()`, which waits until there are free pages. Pages become free when modified pages are written to disk, and the threads that finish this I/O need `sVnodeLock` in `put_vnode_async()`. So each side waited for the other.

The vnode table now gets its memory with `HEAP_DONT_WAIT_FOR_MEMORY`. If there is none, the table keeps its old size and is resized at a later insert or removal. `Insert()` and `Remove()` already ignored a failed resize, so no caller changes.

The mount table gets the same allocator in the third commit. It is resized with `sMountLock` write locked, and `create_new_vnode_and_lock()` waits for that lock while it holds `sVnodeLock`, so a waiting resize there could end the same way. That one is much less likely, as the table only grows with the 13th mounted volume. I found it by reading the code and have not seen it happen.

Please merge #2183 first. It fixes the memory accounting for a new slab area when pages run out. Without it, an allocation that doesn't wait can hit an assertion in a KDEBUG kernel, and this change adds such allocations.

The first commit is needed to build the second: `BOpenHashTable`'s `HashTable` typedef left out the allocator, so the iterator of a table with its own allocator did not compile. Tables with the default allocator are not affected.

## Revert plan

Revert the commits in reverse order. Nothing on disk and no public interface changes.

## How this was tested

- x86_64, VM with 2 CPUs and 6 GB: 25 rounds of 45 seconds, each listing directories with 12,011 files over and over while `stress-ng --vm` uses 95% of the memory and other programs write to BFS. Without the change the system froze in round 13; the kernel debugger showed `vfs_vnode_lock` held by the low resource manager, which was waiting in `reserve_pages()` below `free_vnode()`, and an I/O thread waiting for the lock in `put_vnode_async()`. With the change, both runs finished all 25 rounds, and `checkfs` found no errors.
- The freeze was first seen in another test (`stress-ng` with 60% memory use and writes to FAT), with the same two stack traces.
- 32-bit (x86_gcc2), VM: the same test, two runs without and two with the change. All four finished, with about the same number of directory listings (2,339 to 2,550), and `checkfs` found no errors. So the freeze did not show up on 32-bit, and this only shows that the change does no harm there.
- Real hardware (laptop, 8 CPUs, 32 GB, NVMe, with #2183): 20 rounds of 60 seconds with 24,000 files, and 320 unmounts of 16 small BFS volumes, without a panic; `checkfs` found no errors on the 16 volumes or the boot disk. Memory got low only once in this run. A second run left only 21 to 194 MB free in each round. 11 rounds finished, then the laptop froze in round 12. The kernel debugger showed a different deadlock, in code this PR doesn't touch: a BFS write held the journal while it waited for pages, and the low resource manager waited for the journal in `bfs_put_vnode()`. No thread was in the vnode or mount table code. I'm working on a separate fix for that.
- Mount loop (x86_64 VM): 16 BFS volumes mounted and unmounted 20 times. The stock kernel and the kernel with this change gave the same result: 6 of 320 unmounts were busy at first and worked on the second try, with no other error.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
