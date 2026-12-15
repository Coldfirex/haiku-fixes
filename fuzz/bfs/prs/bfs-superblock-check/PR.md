Title: bfs: check the super block before using its values

disk_super_block::IsValid() shifted by the block shift and the allocation group shift and divided by the group size before checking them. They come from the disk: a shift count of 64 or more is undefined (on x86 only its low bits are used, so a block shift of 0x4000000b passed the check as 11, and the bitmap buffer was then allocated with another size), and a group shift of 32 or more made the divisor of divide_roundup() 0. The log, root and index directory runs were never checked, so a run in an allocation group that does not exist (negative or past the last one) gave block numbers outside the volume, which the block cache answers with a panic(). log_start and log_end were not checked either: a log end far past the log overflowed the free log block count (Journal::FreeLogBlocks()) on the first transaction. And a log run that overlaps the block bitmap made the journal write its entries over bitmap blocks that the block cache holds, which panics when the volume is unmounted.

Now the block and group shifts are checked before they are used: a block is 1024 to 65536 bytes, as a B+tree node of 1024 bytes must fit in one, and a group has at most 65536 blocks, as a block_run's start has 16 bits. The volume size must fit in an off_t in bytes, a group must not have more bitmap blocks than it needs, and the log, root and index runs must lie on the volume, and log_start and log_end must not point past the end of the log (the journal takes them modulo the log size, and Volume::Initialize() stores the first block of the log in them). The log must start after the block bitmap, and the root and index directories after the log, as mkbfs lays them out and as the allocator reserves them; a zero run is accepted for both, as a volume made with "noindex" has no index directory, and Volume::Initialize() checks the super block before it creates the root directory. Volumes made by mkbfs (with and without indices) meet all of these.

Found by fuzzing BFS images with bfs_shell (built with AddressSanitizer and UBSan). Haiku has the same code.

## Found by / Other systems

- **Found by:** fuzzing BFS images with `bfs_shell` built with AddressSanitizer and UBSan (bfsfuzz, 80000 damaged images per final build); then confirmed with the running kernel's bfs on the same images (VM 108 x86_64, VM 109 x86_gcc2).
- **Other systems:** Haiku master and R5OS refuse an allocation group shift above 16; RenkuOS did not. air/OS and R5OS also check that the log and the root directory lie on the volume. This change was written without that code and checks more (the index directory, the order of bitmap, log and root).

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
