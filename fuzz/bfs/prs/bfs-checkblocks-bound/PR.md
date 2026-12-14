Title: bfs: CheckBlocks() must not read past the allocation groups

The loop in BlockAllocator::CheckBlocks() first compared groupBlock with fGroups[group].NumBitmapBlocks(), and only then checked whether any blocks were left. After it has checked a bitmap block, the last one of its group, it moves on to the next group; if that was the last group, group becomes fNumGroups, and the loop test read fGroups[fNumGroups], one past the array, before the length test ended the loop.

This happens on every mount of a volume with a single allocation group whose bitmap fits in one block, as BlockAllocator::_Initialize() checks that the blocks up to the end of the log are reserved; the value read does not change the result, as length is 0 then, but AddressSanitizer reports it.

Test length first, and stop after the last group.

Found by fuzzing BFS images with an AddressSanitizer build of bfs_shell.

## Found by / Other systems

- **Found by:** fuzzing BFS images with `bfs_shell` built with AddressSanitizer and UBSan (bfsfuzz, campaigns c1-c15 in haiku-fixes fuzz/bfs); then confirmed with the running kernel's bfs on the same images (VM 108 x86_64, VM 109 x86_gcc2).
- **Other systems:** TODO per branch.
- Haiku has the same code as RenkuOS.

## Revert plan

Revert the commit. Nothing depends on it; a volume damaged this way then again reaches the code path it guards.

## How this was tested

TODO (shared section: fuzz regressions, kernel rounds 2-5, soak, crash tests, boot loader).

Assisted-by: Claude Opus 5.5
