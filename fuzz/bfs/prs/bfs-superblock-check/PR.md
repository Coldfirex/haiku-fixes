Title: bfs: check the super block before using its values

disk_super_block::IsValid() shifted by the block shift and the allocation group shift and divided by the group size before checking them. They come from the disk: a shift count of 64 or more is undefined (on x86 only its low bits are used, so a block shift of 0x4000000b passed the check as 11, and the bitmap buffer was then allocated with another size), and a group shift of 32 or more made the divisor of divide_roundup() 0. The log, root and index directory runs were never checked, so a run in an allocation group that does not exist (negative or past the last one) gave block numbers outside the volume, which the block cache answers with a panic(). log_start and log_end were not checked either: a log end far past the log overflowed the free log block count (Journal::FreeLogBlocks()) on the first transaction. And a log run that overlaps the block bitmap made the journal write its entries over bitmap blocks that the block cache holds, which panics when the volume is unmounted.

Now the block and group shifts are checked before they are used: a block is 1024 to 65536 bytes, as a B+tree node of 1024 bytes must fit in one, and a group has at most 65536 blocks, as a block_run's start has 16 bits. The volume size must fit in an off_t in bytes, a group must not have more bitmap blocks than it needs, and the log, root and index runs must lie on the volume, and log_start and log_end must not point past the end of the log (the journal takes them modulo the log size, and Volume::Initialize() stores the first block of the log in them). The log must start after the block bitmap, and the root and index directories after the log, as mkbfs lays them out and as the allocator reserves them; a zero run is accepted for both, as a volume made with "noindex" has no index directory, and Volume::Initialize() checks the super block before it creates the root directory. Volumes made by mkbfs (with and without indices) meet all of these.

Found by fuzzing BFS images with bfs_shell (built with AddressSanitizer and UBSan). Haiku has the same code.

## Found by / Other systems

- **Found by:** fuzzing BFS images with `bfs_shell` built with AddressSanitizer and UBSan (bfsfuzz, campaigns c1-c15 in haiku-fixes fuzz/bfs); then confirmed with the running kernel's bfs on the same images (VM 108 x86_64, VM 109 x86_gcc2).
- **Other systems:** TODO per branch.
- Haiku has the same code as RenkuOS.

## Revert plan

Revert the commit. Nothing depends on it; a volume damaged this way then again reaches the code path it guards.

## How this was tested

TODO (shared section: fuzz regressions, kernel rounds 2-5, soak, crash tests, boot loader).

Assisted-by: Claude Opus 5.5
