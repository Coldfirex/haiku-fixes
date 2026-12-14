Title: bfs: check duplicate fragment links before using them

A B+tree value that links to a duplicate fragment carries the fragment's index in its low 10 bits, and the fragment's array starts with its value count; both come from the disk. A 1024-byte fragment node has room for 16 fragments of 7 values, but the index was used up to 1023, so the iterator (TreeIterator, through bplustree_node::CountDuplicates() and DuplicateAt()), inserting and removing a duplicate, and the B+tree check read and wrote far past the node: a query on a damaged or crafted volume read past the node in kernel memory. The count was not checked by the iterator either. duplicate_array::_FindInternal() compared two values by subtracting them, which can overflow and then misses the value.

Now the fragment index must be within the node in _InsertDuplicate(), _RemoveDuplicate() and the B+tree check, which fail or report the damage otherwise, CountDuplicates() returns no duplicates for an invalid index or count, and _FindInternal() compares the values.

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
