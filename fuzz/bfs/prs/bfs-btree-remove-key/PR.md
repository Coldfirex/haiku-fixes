Title: bfs: check that a removed B+tree key lies within the node's keys

BPlusTree::_RemoveKey() checked that the key to remove lies within the node, but not within the node's key data (all_key_length), which comes from the disk. When the key's end was past all_key_length, the length of the key data moved down after it went negative and, as a size_t, huge: removing a directory entry on a damaged or crafted volume moved memory far past the node (seen as a read of 65472 bytes from a 2048-byte block).

The key must now also end within the key data; otherwise the node is treated as corrupt, as for a key past the node's end.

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
