Title: bfs: an inode's block_run must name the block it is read from

Every inode stores its own block_run (inode_num), and it was never compared with the block the inode was read from. Inode::BlockRun() returns it, and it is used as the inode's location: the file system walkers (checkfs, resizing) push it on their stack and get the vnode for it again later, and an inode is freed through it when it is deleted.

On a damaged volume an inode at block 1698 could claim to be at (-1, 1698). checkfs then pushed that run, its own reference being held for vnode 1698, and when it popped it, put a vnode it never got: the kernel panics ("put_vnode(..): not found!", KDEBUG builds). Deleting such an inode frees the block its block_run names, which can belong to another node.

bfs_get_vnode() now refuses an inode whose block_run does not name its block, as does Inode::InitCheck() for the root and index directories, which are not loaded through it.

Found by fuzzing BFS images with bfs_shell. Haiku has the same code.

## Found by / Other systems

- **Found by:** fuzzing BFS images with `bfs_shell` built with AddressSanitizer and UBSan (bfsfuzz, campaigns c1-c15 in haiku-fixes fuzz/bfs); then confirmed with the running kernel's bfs on the same images (VM 108 x86_64, VM 109 x86_gcc2).
- **Other systems:** TODO per branch.
- Haiku has the same code as RenkuOS.

## Revert plan

Revert the commit. Nothing depends on it; a volume damaged this way then again reaches the code path it guards.

## How this was tested

TODO (shared section: fuzz regressions, kernel rounds 2-5, soak, crash tests, boot loader).

Assisted-by: Claude Opus 5.5
