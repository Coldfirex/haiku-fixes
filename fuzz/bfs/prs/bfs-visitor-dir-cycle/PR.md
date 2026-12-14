Title: bfs: do not walk a directory twice in FileSystemVisitor

A directory has exactly one entry referring to it, but on a damaged volume another entry can refer to the same directory, even one inside the directory itself or below it. FileSystemVisitor pushed every directory it found on its stack, so such a cycle made checkfs (and resizing) walk the same directories forever, without an error and without any end.

Remember the block number of every directory pushed during a traversal in a small open addressing hash set, and push a directory only the first time it is found. Its other entries are reported with FATAL(). The set holds one off_t per directory, and is freed by Stop(); if it cannot grow, the traversal goes on as before.

The stored parent of the directory is not used to pick the right entry: with a wrong parent field (which checkfs could otherwise just report) a whole subtree would be skipped, and in repair mode its blocks would then be freed as unused.

The extra entry itself is left in place.

Found by fuzzing BFS images with bfs_shell; checkfs on such an image never returned, in fs_shell and in the kernel.

## Found by / Other systems

- **Found by:** fuzzing BFS images with `bfs_shell` built with AddressSanitizer and UBSan (bfsfuzz, campaigns c1-c15 in haiku-fixes fuzz/bfs); then confirmed with the running kernel's bfs on the same images (VM 108 x86_64, VM 109 x86_gcc2).
- **Other systems:** TODO per branch.
- Haiku has the same code as RenkuOS.

## Revert plan

Revert the commit. Nothing depends on it; a volume damaged this way then again reaches the code path it guards.

## How this was tested

TODO (shared section: fuzz regressions, kernel rounds 2-5, soak, crash tests, boot loader).

Assisted-by: Claude Opus 5.5
