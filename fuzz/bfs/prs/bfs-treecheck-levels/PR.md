Title: bfs: limit the B+tree levels TreeCheck allocates for

BPlusTree::Validate() (checkfs) allocates one offset per tree level, and _ValidateChildren() recurses down to the level count from the tree's header on disk. A damaged header declared 1073741825 levels: checkfs then allocated and initialized 8 GB on 64-bit. On 32-bit, sizeof(off_t) * levels wraps around to 8 bytes, malloc() succeeds, and the loop that initializes the array writes far past it.

A level is only added when the root is full, so each level had at least twice as many nodes as the one above it, and BFS never shrinks a tree's stream. A tree of at most 2^53 nodes therefore has fewer than 64 levels: limit TreeCheck to the declared count, but at most 64. The header's count is still compared with the levels found, and a tree that goes deeper is reported as surpassing the maximum level.

Found by fuzzing BFS images with bfs_shell: checkfs took 5 GB and 12 seconds for a 16 MB image.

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
