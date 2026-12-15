Title: bfs: do not walk a directory twice in FileSystemVisitor

A directory has exactly one entry referring to it, but on a damaged volume another entry can refer to the same directory, even one inside the directory itself or below it. FileSystemVisitor pushed every directory it found on its stack, so such a cycle made checkfs (and resizing) walk the same directories forever, without an error and without any end.

Remember the block number of every directory pushed during a traversal in a small open addressing hash set, and push a directory only the first time it is found. Its other entries are reported with FATAL(). The set holds one off_t per directory, and is freed by Stop(); if it cannot grow, the traversal goes on as before.

The stored parent of the directory is not used to pick the right entry: with a wrong parent field (which checkfs could otherwise just report) a whole subtree would be skipped, and in repair mode its blocks would then be freed as unused.

The extra entry itself is left in place.

Found by fuzzing BFS images with bfs_shell; checkfs on such an image never returned, in fs_shell and in the kernel.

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
