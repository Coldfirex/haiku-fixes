Title: bfs: reserve only the free blocks when repairing the reserved area

When mounting finds that some blocks of the super block, the block bitmap or the log are not marked in use, BlockAllocator::_Initialize() allocates the whole range again from allocation group 0. That counts the blocks that were already marked a second time, and under KDEBUG AllocationBlock::Allocate() panics: "blocks already set!". It also assumes the range lies within the first allocation group, and it computes used_blocks from the free count taken before the repair, so the super block ends up with too few used blocks ("volume reports 4692 used blocks, correct is 4693" from checkfs afterwards).

Find the runs of reserved blocks that are marked free with CheckBlocks(), allocate only those, one allocation group at a time, and take them off the free count.

Found by fuzzing BFS images and mounting them on a KDEBUG kernel. On a volume whose bitmap has the bits of reserved blocks 3-7 and 9 cleared, checkfs finds no errors after mounting it once.

Haiku has the same code.

## Found by / Other systems

- **Found by:** fuzzing BFS images with `bfs_shell` built with AddressSanitizer and UBSan (bfsfuzz, campaigns c1-c15 in haiku-fixes fuzz/bfs); then confirmed with the running kernel's bfs on the same images (VM 108 x86_64, VM 109 x86_gcc2).
- **Other systems:** TODO per branch.
- Haiku has the same code as RenkuOS.

## Revert plan

Revert the commit. Nothing depends on it; a volume damaged this way then again reaches the code path it guards.

## How this was tested

TODO (shared section: fuzz regressions, kernel rounds 2-5, soak, crash tests, boot loader).

Assisted-by: Claude Opus 5.5
