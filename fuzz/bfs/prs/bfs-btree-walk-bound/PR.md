Title: bfs: stop B+tree walks that run in a cycle

A damaged B+tree can link its nodes into a cycle. Only _SeekDown() bounds how far it walks (by the header's level count); the other walks only stop when a node links to itself. A cycle through two or more nodes makes them run forever while they hold the inode's lock: listing a directory prints the same entries without end, and a query or lookup never returns.

Count the nodes each walk visits and give up with an error once it has visited more nodes than the tree can hold: nodes lie below the tree's maximum size, where its stream has blocks. A walk through an intact tree visits each node at most once, so it never reaches that bound.

This covers TreeIterator::Goto(), Traverse() (the leaf links and the duplicate links) and Find(), and BPlusTree::Find(), Replace(), _InsertDuplicate() and _RemoveDuplicate() (the duplicate links). _SeekDown() also stops after as many nodes: its bound, the level count from the header, can be damaged as well. A TreeIterator starts counting again after Goto() and Find(), and when Update() moves it to another node, since it may then pass nodes it has passed before.

Found by fuzzing BFS images with bfs_shell: a directory whose leaf nodes link to each other in a loop made "ls" list its entries forever. Duplicate nodes linked in a loop made creating a file hang in _InsertDuplicate().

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
