block_cache: finish a block's read when it fails, too

When the block cache reads a block from the disk, it marks the block as being read and counts it. If the read failed, it removed the block, but left the count as it was and did not wake the threads waiting for that block:

- unmounting the volume hung forever, because `block_cache_delete()` waits until no block is being read;
- other threads that wanted the same block at that moment hung forever, too.

One unreadable metadata block is enough. Now the block is unmarked in both cases. Waiting threads must not look at the block after a failed read, as it has been freed, so `wait_for_busy_reading_block()` waits only once; its only caller looks the block up again anyway.

## Found by / Standard / Other systems

- **Found by:** a test that cuts an image file while the BFS volume in it is in use. The kernel debugger showed `unmount` waiting in `block_cache_delete()`, with 116 blocks counted as being read and no read going on.
- **Standard:** none applies; an I/O error must be reported to the caller, not block the volume.
- **Other systems:** Haiku, air/OS and R5OS have the same code as RenkuOS here.

## Revert plan

Revert the commit; nothing depends on it. After a failed read, the volume can then not be unmounted again.

## How this was tested

TODO

## Known limits

- Each waiting thread tries the read again itself, one after the other. With a disk that takes long to report an error, the last one waits for all of them.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
