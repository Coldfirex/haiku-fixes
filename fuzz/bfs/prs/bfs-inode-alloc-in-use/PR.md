Title: bfs: don't give a new inode the ID of a vnode in use

When the block bitmap of a damaged volume marks the block of an inode in use as free, creating a file can be given that block. The new inode then gets the ID of the inode in use, and publishing its vnode makes the VFS panic: "vnode 2:514 already exists".

Before InodeAllocator::New() publishes the new vnode, ask the VFS with get_vnode_removed() whether a vnode with that ID is loaded. If it is, fail with B_BAD_DATA and report that the bitmap is wrong; checkfs repairs it. get_vnode_removed() only looks the vnode up in the VFS hash table, so creating files does not get slower.

An inode in use that is not loaded is not detected: its block is overwritten, as before. Detecting that would need a disk read for every created file.

Found by fuzzing BFS images with bfs_shell: the bitmap marked the root directory's block free, and the next file created there got the root's ID.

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
