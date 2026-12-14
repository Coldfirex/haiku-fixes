Title: bfs: refuse an index that has no B+tree

Index::SetTo() looks the index up by name in the index directory and takes the inode it finds there, whatever that inode is. Only a directory gets a B+tree, so on a damaged or crafted volume whose index entry points to a file, the index's Node()->Tree() was NULL. Index::Update() checks for that, but a query on that attribute created its index iterator on the NULL tree and crashed in BPlusTree::_AddIterator().

Now SetTo() fails with B_BAD_DATA when the inode has no B+tree, and puts the inode back. Queries then treat the attribute as not indexed, as they do for a missing index, and index updates fail with B_BAD_INDEX, as before.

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
