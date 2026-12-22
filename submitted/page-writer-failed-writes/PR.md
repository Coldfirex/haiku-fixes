Part of #1448 (USB disk unplugged during a copy). Stacked on #1593 (same lines of `vm_page_writer.cpp`); merge order: #1593, then this, then the rest of the #1448 set (vfs-notifier-vnode-free, bfs-journal-ioerror, io-scheduler-notifier-teardown, usb-disk-removed-request, vfs-unmount-root-ref).

When a disk is gone, or fails every write, its modified pages stay in the queue of its page writer. `PageWriteWrapper::Done()` puts failed pages of files back into the modified queue, so the queue stays over its quota, and the writer tries them again and again. `do_cache_io()` calls `WaitIfOverQuota()` with no time limit, so `write()` waited forever, with the file system's locks held: unmount and `sync` hung behind it. Seen when a USB stick was unplugged during `cp`: cp in `WaitIfOverQuota()`, the page writer getting "Bad file descriptor" for every page, the forced unmount in `Journal::_FlushLog()`. `kill -9` of cp let everything finish.

This change:

- Those who wait for the quota get `B_IO_ERROR` once nothing could be written for 5 seconds and at least half of the pages the writer tries have failed. Pages it does not try (see #1593) don't count. One page that is written ends this at once, so a disk that comes back works again, and a few bad pages don't fail the writes of the many behind them.
- Threads already waiting are woken and get the error too.
- While failing, the page writer rests 100 ms between runs instead of spinning on the device.
- Failed writes are logged as one line at most every 10 seconds, with the number of pages that failed since the last line, instead of one line per page. The per-page lines flooded the syslog and slowed down `sync`. Runs where only some pages failed (a few bad blocks) are logged too, and the last failures are printed within about 3 seconds once no more runs come.
- `PageWriteTransfer::SetStatus()` reports a short write as `B_PARTIAL_WRITE`, not `B_ERROR`. That happens when the file was cut after its pages were taken, not on a disk error. `Done()` treats every status but `B_OK` alike, so pages are handled as before. Short writes are not logged and do not count towards failing the writes of the queue, as in `vm_page_write_modified_page_range()`.

Limit: when a failing disk shares the default queue with a working one, the working disk's writes keep resetting the count, so the failing disk's writers can still wait as before. This change does not make that worse.

POSIX lists [EIO] for `write()` when "a physical I/O error has occurred". Linux never makes a writer wait on dirty pages without a limit either: `balance_dirty_pages()` throttles in pauses of at most 200 ms (`MAX_PAUSE`) and looks again each time.

Haiku master, air/OS and R5OS have the same unbounded `WaitIfOverQuota()`. I found no fix for this in any of them or in RenkuOS.

## Revert plan

Revert both commits. Nothing else depends on them. Writes to an unplugged disk then wait forever again, holding the file system's locks, and failed writes are logged once per page again. If #1593 is reverted too, revert these first.

## How this was tested

Each build was installed over a nightly (x86_64: hrev60072+2732, later +3365; x86 gcc2: hrev60072+3092), and the md5 of the loaded kernel and add-ons was checked after the restart. checkfs output was kept in full, with its exit status.

| | Without the change | With the change |
|---|---|---|
| x86_64 VM, unplug during `cp -r` onto an EHCI usb-storage stick (`device_del`), with usb-disk-removed-request and the vfs lock order fix (version before untried pages stopped counting) | cp never ends; unmount and sync hang | 5 of 5 rounds pass, 4 of them with a manual unmount: cp fails 16-22 s after the unplug, unmount returns, sync 0 s, stick works again when plugged back |
| x86_64 VM, the whole #1448 set (this, #1592, #1593, vfs-notifier-vnode-free, #1495/#1563/#1717/#1718, bfs-journal-ioerror, io-scheduler-notifier-teardown, usb-disk-removed-request, vfs-unmount-root-ref) | | unplug: cleaned up 5 of 5, 0 panics, sync done 5 of 5, re-plugged stick writable 5 of 5, boot disk file intact after power cut 6 of 6 |
| x86 gcc2 VM, a BFS volume in an image file that is cut while 4 processes write to it (10 rounds) | writers hang in round 3 | all writers end; 10 of 10 rounds with #1592, every unmount done, `checkfs -c` exit 0, 0/0/0 |
| x86 gcc2 VM, the whole #1448 set | | unplug: cleaned up 5 of 5, sync done, file on the boot disk intact 6 of 6 after a power cut, 0 panics; 6 x 300 s soak: 676 copies, 0 bad; checkfs exit 0 on both disks |
| x86_64 laptop (Dell XPS 15 9560, real USB 3 disk), the whole #1448 set: USB disk pulled out by hand during `cp -r`, 3 times | | each time the volume unmounted by itself, cp stopped (within 15 s), sync done, 0 panics; failed writes logged as one line per file; plugged back in: mounted, `checkfs -c` exit 0, 0/0/0, 1.35 GiB / 1.32 GiB of copied files intact |

- Slow disk that doesn't fail (1 MB/s limit, 120 MB file, x86_64): cp ends without an error after 124 s, data identical, nothing logged.
- Log volume on a working disk (x86 gcc2 VM, on #1593): 4 threads write, `fsync()` and `msync()` files that another thread truncates every 1-5 ms, 120 s. With #1593 alone: 7275 "Failed to write page" lines (one per short write against the cut). With this change too: none, 2 of 2 runs; `checkfs -c` exit 0.
- Failed-write logging (second commit, x86_64 and x86 gcc2 VMs, QEMU blkdebug disk that fails writes at 100, 150 and 200 MiB, BFS, with an AHCI driver fix that reports those errors; the stock AHCI driver hides them): partly failed runs are now logged, one line every 10-12 s; with 4 writers that keep truncating their files, 7-8 lines in 80-90 s (x86_64 and x86 gcc2); the last failures were printed 3 s after the writers stopped; `checkfs -c` exit 0, 0 panics.
- The same 4 writers on a FAT volume whose disk is removed from the VM (QEMU `drive_del`) 15 s in, 100 s, x86_64: 8 lines in 104 s, one every 10 s, 0 panics.
- Regression soaks on working disks (6 x 300 s copy/compare, revio, filerace on two disks):
  - x86_64 with #1592 and #1593: 1120 copies, then the vfs-notifier-vnode-free deadlock load 3 x 1200 s. No hang, 0 panics, 0 "failed to write" lines; checkfs exit 0, 0 not allocated, 0 already set.
  - x86 gcc2 with #1593: 558 copies; checkfs exit 0 on both disks.
  - The whole set on x86_64: 1036 copies, 0 bad; checkfs exit 0. The /boot "88512 could be freed" is also there on the stock image.
  - The only incomplete copies were on the full 4 GiB scratch disk.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)

