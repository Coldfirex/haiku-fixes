Title: bfs: check the B+tree header sizes before using them

bplustree_header::IsValid() computed the root node pointer modulo the node size from the B+tree header before checking the node size. A header with a node size of 0 divided by zero: opening a directory, an attribute directory or an index of a damaged or crafted volume panicked the kernel.

BFS writes nodes of BPLUSTREE_NODE_SIZE (1024) bytes only, as BeOS did, and the node code expects a node to lie within one block. So the node size must now be BPLUSTREE_NODE_SIZE, checked first; any other header is refused as invalid, as it was for a bad magic or root node pointer.

The maximum size from the header was used in IsValidLink() as MaximumSize() - NodeSize(), a signed overflow for a maximum size near INT64_MIN. A tree holds at least its header node, so the maximum size must now be at least one node.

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
