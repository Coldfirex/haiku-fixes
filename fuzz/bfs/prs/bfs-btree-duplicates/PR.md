Title: bfs: check duplicate fragment links before using them

A B+tree value that links to a duplicate fragment carries the fragment's index in its low 10 bits, and the fragment's array starts with its value count; both come from the disk. A 1024-byte fragment node has room for 16 fragments of 7 values, but the index was used up to 1023, so the iterator (TreeIterator, through bplustree_node::CountDuplicates() and DuplicateAt()), inserting and removing a duplicate, and the B+tree check read and wrote far past the node: a query on a damaged or crafted volume read past the node in kernel memory. The count was not checked by the iterator either. duplicate_array::_FindInternal() compared two values by subtracting them, which can overflow and then misses the value.

Now the fragment index must be within the node in _InsertDuplicate(), _RemoveDuplicate() and the B+tree check, which fail or report the damage otherwise, CountDuplicates() returns no duplicates for an invalid index or count, and _FindInternal() compares the values.

Found by fuzzing BFS images with bfs_shell (built with AddressSanitizer and UBSan). Haiku has the same code.

## Found by / Other systems

- **Found by:** fuzzing BFS images with `bfs_shell` built with AddressSanitizer and UBSan (bfsfuzz, 80000 damaged images per final build); then confirmed with the running kernel's bfs on the same images (VM 108 x86_64, VM 109 x86_gcc2).
- **Other systems:** Haiku master, air/OS and R5OS have the same code as RenkuOS (checked 2026-12-15).

## Revert plan

Revert the commit. Nothing depends on it; a volume damaged this way then again reaches the code path it guards.

## How this was tested

All BFS fixes from this fuzzing were tested together; this change also builds alone without warnings on x86 gcc2.

- `bfs_shell` with AddressSanitizer and UBSan: every saved crash and hang image now finishes without a report, undamaged volumes give the same output as before, new volumes (1 to 8 KiB blocks, with and without indices) can be created and used, and 240000 further damaged images gave no crash and no hang.
- Running kernel, x86_64 and x86 gcc2 VMs, 100 of the saved images mounted, listed, queried, checked and written to: none crashes the kernel. 5 of them still stop a nightly kernel in BFS's own `Volume::Panic()`, which enters the debugger on detected damage when the kernel is built with `KDEBUG`. That is intended and not changed here.
- Undamaged volumes, both VMs, BFS as the boot volume: the stress-ng file system stressors give the same results with and without the changes, and `checkfs` finds no lost or doubly used blocks after 4 hard resets each.
- x86 gcc2 VM: 120 cycles of random appends, cuts and `fsync()` with remount, comparison and `checkfs`, 0 wrong bytes; 12 hard resets during writes, all 572 MB that `sync()` had written were right.

TODO: repeat on current main, x86_64, real hardware (laptop, USB disk).

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
