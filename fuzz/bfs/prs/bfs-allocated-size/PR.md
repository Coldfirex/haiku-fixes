Title: bfs: check an inode's data stream sizes when reading the inode

`bfs_inode::InitCheck()` did not check the sizes in an inode's data stream, although they come from the disk and are used to compute offsets and block counts. On a damaged volume these computations can overflow, and `Inode::AllocatedSize()`, which `stat()` uses, could divide by zero: listing a directory panicked the kernel.

`InitCheck()` now refuses an inode whose size or block ranges are negative or larger than the volume. BFS files have no holes, so all blocks of a file are allocated. A short symlink keeps its target in the data stream and is not checked. `AllocatedSize()` counts only the inode when there is a double indirect range but no run for it.

## Found by / Other systems

- **Found by:** fuzzing BFS images with `bfs_shell` built with AddressSanitizer and UBSan; then confirmed with the running kernel on the same image (divide error in `Inode::AllocatedSize()` from `ls`).
- **Other systems:** TODO. Haiku has the same code as RenkuOS.

## Revert plan

Revert the commit (`Inode.cpp` only). Nothing depends on it; listing a directory on such a damaged volume then panics the kernel again.

## How this was tested

TODO (shared section, as in the other fuzzing PRs).

Assisted-by: Claude Opus 5.5
