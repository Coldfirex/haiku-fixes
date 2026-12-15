Title: bfs: check an inode's data stream sizes when reading the inode

`bfs_inode::InitCheck()` did not check the sizes in an inode's data stream, although they come from the disk and are used to compute offsets and block counts. On a damaged volume these computations can overflow, and `Inode::AllocatedSize()`, which `stat()` uses, could divide by zero: listing a directory panicked the kernel.

`InitCheck()` now refuses an inode whose size or block ranges are negative or larger than the volume. BFS files have no holes, so all blocks of a file are allocated. A short symlink keeps its target in the data stream and is not checked. `AllocatedSize()` counts only the inode when there is a double indirect range but no run for it.

## Found by / Other systems

- **Found by:** fuzzing BFS images with `bfs_shell` built with AddressSanitizer and UBSan; then confirmed with the running kernel on the same image (divide error in `Inode::AllocatedSize()` from `ls`).
- **Other systems:** Haiku master, air/OS and R5OS have the same code as RenkuOS (checked 2026-12-15).

## Revert plan

Revert the commit (`Inode.cpp` only). Nothing depends on it; listing a directory on such a damaged volume then panics the kernel again.

## How this was tested

All BFS fixes from this fuzzing were tested together; this change also builds alone without warnings on x86 gcc2.

- `bfs_shell` with AddressSanitizer and UBSan: every saved crash and hang image now finishes without a report, undamaged volumes give the same output as before, new volumes (1 to 8 KiB blocks, with and without indices) can be created and used, and 240000 further damaged images gave no crash and no hang.
- Running kernel, x86_64 and x86 gcc2 VMs, 100 of the saved images mounted, listed, queried, checked and written to: none crashes the kernel. 5 of them still stop a nightly kernel in BFS's own `Volume::Panic()`, which enters the debugger on detected damage when the kernel is built with `KDEBUG`. That is intended and not changed here.
- Undamaged volumes, both VMs, BFS as the boot volume: the stress-ng file system stressors give the same results with and without the changes, and `checkfs` finds no lost or doubly used blocks after 4 hard resets each.
- x86 gcc2 VM: 120 cycles of random appends, cuts and `fsync()` with remount, comparison and `checkfs`, 0 wrong bytes; 12 hard resets during writes, all 572 MB that `sync()` had written were right.

TODO: repeat on current main, x86_64, real hardware (laptop, USB disk).

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
