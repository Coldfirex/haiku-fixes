# vfs: don't wait for memory to resize the vnode table

## Summary

When memory was very low, the whole system could freeze for good. Nothing crashed: both CPUs were idle and nothing answered any more.

The low resource manager frees unused vnodes. `free_vnode()` removes each one from the vnode table with `sVnodeLock` write locked. When the table gets smaller, `BOpenHashTable::_Resize()` allocates the new one with `malloc()`, which waits until there are free pages. Pages become free when modified pages are written to disk, and the threads that finish this I/O need `sVnodeLock` in `put_vnode_async()`. So each side waited for the other.

The vnode table now gets its memory with `HEAP_DONT_WAIT_FOR_MEMORY`. If there is none, the table keeps its old size and is resized at a later insert or removal. `Insert()` and `Remove()` already ignored a failed resize, so no caller changes.

The first commit is needed to build the second: `BOpenHashTable`'s `HashTable` typedef left out the allocator, so the iterator of a table with its own allocator did not compile. Tables with the default allocator are not affected.

## Revert plan

Revert both commits, the vnode table one first. Nothing on disk and no public interface changes.

## How this was tested

- x86_64, VM with 2 CPUs and 6 GB: 25 rounds of 45 seconds, each listing directories with 12,011 files over and over while `stress-ng --vm` uses 95% of the memory and other programs write to BFS. Without the change the system froze in round 13; the kernel debugger showed `vfs_vnode_lock` held by the low resource manager, which was waiting in `reserve_pages()` below `free_vnode()`, and an I/O thread waiting for the lock in `put_vnode_async()`. With the change, both runs finished all 25 rounds, and `checkfs` found no errors.
- The freeze was first seen in another test (`stress-ng` with 60% memory use and writes to FAT), with the same two stack traces.
- 32-bit: TODO vnt-109.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
