Title: kernel/fs: fix stack overflow and deadlock with volumes in image files
Branch: vfs-image-io-main (2f6dfc33e1 + 23285dc18d on main 76688df9fd; same patch-ids e18b3f011dcb, da1889fdc9e5 as the tested c9b266269e + 1dac4c8f59)

POSTED 2026-12-18 as #1666 (branch vfs-image-io-main, head 23285dc18d).

Two problems with a BFS volume that is in an image file. Both come from how a large I/O request is continued: do_iterative_fd_io() splits it into sub requests for at most 8 pieces of the file, and when these are done, the code that reports the finished I/O starts the next 8.

**1. Kernel stack overflow.** Some devices transfer the data before the call returns, for example the disk device of a registered image file. Each 8 pieces then start the next 8 from inside the same call, deeper and deeper on the 20 KiB kernel stack. `fsync()` of a fragmented file ended in a double fault. Now the running call does the next pieces itself when it is done.

**2. All I/O of a disk stops.** If the image file is mounted directly (`mount -t bfs file directory`), starting the next pieces calls the file system the image file is on. `bfs_io()` read locks the inode of the image file until the I/O is finished:

- The block writer wants to write to the image file, and waits for the readers.
- The thread that reports finished I/O starts the next pieces, needs the read lock, and waits behind the block writer.
- The readers wait for that thread to report their I/O as finished.

Now, if the volume is in a regular file, the thread that started the request waits for the pieces and starts the next ones. Requests of up to 8 pieces stay asynchronous, and nothing changes for disks.

## Found by / Other systems

- **Found by:** (1) `stress-ng --filerace` on a BFS volume in an image file, double fault on a laptop (x86_64). (2) Filling a BFS image file from 4 threads; reproduced on the unmodified nightly hrev60072+2732, built 2026-12-13, which froze after 3 rounds.
- **Other systems:** Haiku master, air/OS and R5OS have the same code (checked 2026-12-15). Linux's loop driver and FreeBSD's `md` do the I/O to an image file in threads of their own, not where finished I/O is reported.

## Revert plan

Revert the two commits, the second one first; the second needs the first. Nothing else depends on them.

## How this was tested

Image files made of 16384 separate pieces on a BFS disk, filled by 4 writers, then remount, `checkfs` and comparison of all data. The kernels with and without the fix used the same BFS, which included other BFS fixes that are in review.

| | without the fix | with the fix |
|---|---|---|
| x86 gcc2 VM | froze in round 15 | 180 of 180 rounds right |
| x86_64 VM | froze in round 16 | 180 of 180 rounds right |

- Laptop (x86_64, real hardware, image on a USB disk), the same test with 10 cycles per block size and the image-in-image step: no hang, all `checkfs` runs clean. Some cycles read back wrong bytes; the same cycles fail with the same bytes on the unmodified kernel and BFS with no image file at all, so that is a separate BFS bug, not this change.

- An image file inside an image file works on both.
- x86_64, test kernel in which reads of the image file sometimes fail: 240 reads, 183 right, 57 ended with an error, none with wrong data, no hang.
- x86_64, 8 `stress-ng` file system loads of 60 s each in an image: all finish, `checkfs` clean.
- Image file cut while its volume is mounted and being written (x86_64, 40 rounds of 4 writers, the file emptied or cut to 3 MB): with and without the fix, all 40 rounds go on with I/O errors only. Each time, the inner volume unmounts, and afterwards the outer volume unmounts with `checkfs -c` clean. This needs fixes that are still in review (#1592, #1493, #1593 and two more page writer changes); without them both kernels hang alike. On the laptop, with the fix, the same 40 rounds pass, and `checkfs -c` of the outer volume is clean.
- Stack use (1), x86_64, a file of 6000 pieces: deepest point 14536 of 20480 bytes without the fix; with it, not deeper than other threads (8040). The double fault itself was not reproduced in a VM; it needs the deeper driver stack of the laptop.

## Known limits

- `do_synchronous_iterative_vnode_io()` (used for a file system without an `io()` hook, or when memory is short) treats `B_BUFFER_OVERFLOW` from `get_vecs` as an error and does not handle sparse vecs. Seen by reading only, not changed here.
- Speed, x86_64, 100 MB in an image of 65536 pieces, 5 runs each: write 1.34 to 1.41 s without, 1.19 to 1.73 s with the fix; read 1.34 to 1.41 s and 1.20 to 1.85 s. More spread, no clear difference; a small slowdown cannot be ruled out.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
