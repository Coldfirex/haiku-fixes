Title: bfs: check an inode's small data items when reading the inode

The small_data items (attributes stored in the inode) carry their name and data sizes. small_data::IsLast() only checks that an item's header starts within the inode; the code that walks the items then trusts the sizes: Next() jumps by them, the name is compared with strcmp(), and _RemoveSmallData() moves and clears the items with memmove() and memset() using them. An item claiming more bytes than are left in the inode made those read and write past the inode's block: removing an attribute of a file on a damaged or crafted volume overwrote kernel memory after the block.

bfs_inode::InitCheck(), which every inode passes when it is read, now walks the items and refuses the inode when one does not end within it or its name is not terminated. BFS writes items that way (as BeOS did), so intact inodes are unaffected.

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
