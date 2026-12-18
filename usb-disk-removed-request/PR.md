# usb_disk: finish requests for a disk that was removed

Part of #1448.

## Problem

`usb_disk_io()` returned an error for a removed disk (also for no media
and during a media change) without finishing the request. For a part of
a file's I/O (`do_iterative_fd_io()`) and for the page writer's
asynchronous writes, nobody else finishes it, so the thread waits in
`IORequest::Wait()` forever and cannot be killed. The request also keeps
its references to the file and the disk, so the volume cannot be
unmounted.

Seen when a USB disk is pulled while files are copied to it: unmount
hung in `fs_sync()` -> `VMCache::WriteModified()` ->
`vfs_write_pages()` -> `IORequest::Wait()` while the disk's I/O
scheduler was idle.

## Fix

Finish the request with the error, as `devfs_io()`, `scsi_disk` and
`scsi_cd` already do. The device lock is released first: finishing the
request can put the last file descriptor of a removed disk, and
`usb_disk_close()` takes that lock.

Ported from air/OS (MIT, commit dc5e9bef7b62, author kept), with the
lock change added. Haiku has the same code without the fix.

## Revert plan

Revert the one commit. Only `usb_disk.cpp` changes; nothing else
depends on it. After a revert, pulling a USB disk during writes can
again leave unmount and the writing thread stuck.

## How this was tested

- x86_64 (VM 108, EHCI usb-storage removed with `device_del` during a
  copy, then unmount): stock driver: unmount stuck in all 4 rounds
  looked at (in KDL: the first part of the request refused and never
  finished). With the fix: 0 of 3, then 10 more rounds, all cleaned up,
  no panic.
- x86_gcc2 (VM 109): 5 of 5 unplugs clean (3 with an unmount running),
  file on the boot disk intact, 1200 image mounts, no panic; soak
  6 x 300 s, 572 copies, 0 bad.
- The tested builds also held the other #1448 fixes; the loaded driver
  was checked by md5 before every round.

## Known limits

- Not tested alone, only together with the other #1448 fixes.
- The no-media and media-change paths were not tested (no card reader
  in the test setup).
- `mmc_disk` has the same early returns; it is left for a separate
  change.
- This lets the kernel get through a pulled disk; it does not make BFS
  on that disk handle the errors. Pulling the disk during `cp -r` onto it
  can still stop the kernel in BFS (a file created in an aborted
  transaction: "transaction N aborted, inode ... still around!"); that is
  a separate BFS fix, which plain main needs anyway: a full disk reaches
  the same panic.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
