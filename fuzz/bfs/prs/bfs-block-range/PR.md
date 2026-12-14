Title: bfs: do not ask the block cache for blocks that are not on the volume

The block cache panics when it is asked for a block number outside the device (get_cached_block(), get_writable_cached_block(), block_cache_sync_etc(): "invalid block number"). BFS took those block numbers from the disk without checking them in several places, so a damaged or crafted volume panicked the kernel when it was mounted, listed or written: the inode of a directory entry (bfs_get_vnode(), Inode::UpdateNodeFromDisk()), a run of a file's data stream when the file was synced (Inode::Sync()), a B+tree node (CachedNode::InternalSetTo()), and the block bitmap when blocks were allocated. Volume::ValidateBlockRun() also accepted a run in the allocation group after the last one (">" instead of ">="), and a run in the last group past the end of the volume; bfs_inode::InitCheck() had the same ">" for the parent and attribute runs.

Now CachedBlock, CachedNode and Inode::Sync() check the block number against the volume size first and fail with B_BAD_DATA, and ValidateBlockRun() and bfs_inode::InitCheck() refuse those runs. BlockAllocator::Trim() returns the error of a bitmap block it could not read instead of using the block.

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
