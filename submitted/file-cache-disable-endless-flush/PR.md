Title: kernel/vm: report that modified pages could not be written

Stacked on #1774 (and #1593 under it): they change the same function. Merge order: #1593, #1774, then this; only the last commit is new here.

`vm_page_write_modified_page_range()` always returned `B_OK`. Pages that could not be written stayed modified, but their error was dropped. Two things followed from that:

1. `fsync()` and `msync(MS_SYNC)` returned 0 although the data never reached the disk.
2. `VMCache::FlushAndRemoveAllPages()` writes the modified pages and repeats until none is left, and only stops early on an error. Since none came, it tried the same pages forever. `file_cache_disable()` uses it, so opening a file with `O_NOCACHE` never returned and kept one CPU busy. Mounting a disk image opens it that way. Found when a `mount` of an image used a CPU for 8 minutes until the machine was reset.

This returns the first error. `FlushAndRemoveAllPages()` already stops at one, so `open(O_NOCACHE)` now fails with it, and `fsync()`/`msync()` report it. POSIX lists [EIO] for `fsync()` when "an I/O error occurred while reading from or writing to the file system"; Linux (since 4.13, per file) and FreeBSD report write-back errors in `fsync()` too.

A short write is not an error of the disk: the file was cut after its pages were taken. Since #1774, `PageWriteTransfer::SetStatus()` gives `B_PARTIAL_WRITE` for it, and this change does not report it.

Callers that ignore the result are unchanged: freeing unused vnodes, `sync`, `delete_area()`, and the file cache's write-behind.

Haiku has the same code. air/OS fixed it in its own synchronous write path, which returns the first failed transfer's error.

## Revert plan

Revert the commit. Nothing depends on it, and #1774 and #1593 below it keep working without it; `fsync()` then again succeeds for data that could not be written, and `open(O_NOCACHE)` loops again when the file's pages can't be written.

## How this was tested

A file whose write-back keeps failing: on a fresh BFS volume (2048-byte blocks), a file of 2048 or 8192 separate block runs. Its write-back fails with "Bad data" every time (the double indirect range, #1493, still open). The file is rewritten through the cache and `fsync()`ed, then opened with `O_NOCACHE`. The first three rows are the same commit on main alone (before it was stacked): kernels built from main 76688df9fd with and without it, BFS from main in both. The stacked version was then tested on x86_64 (fourth row) and on x86 gcc2 (fifth row). md5 of the loaded files checked after each restart.

| | Without the change | With the change |
|---|---|---|
| x86_64 laptop (real hardware, USB disk, nightly hrev60072+3092) | `fsync()` = 0 (also on the nightly's own kernel); 2048-run file | `fsync()` = -1 "Bad data"; `open(O_NOCACHE)` = -1 "Bad data" after 0.6 s |
| x86_64 VM (nightly hrev60072+2732) | `fsync()` = 0; `open(O_NOCACHE)` still running after 7 minutes, one CPU busy; 8192-run file | `fsync()` = -1 "Bad data"; `open(O_NOCACHE)` = -1 "Bad data" after 6.4 s |
| x86 gcc2 VM (nightly hrev60072+2732, kernel built there) | `fsync()` = 0; `open(O_NOCACHE)` still running after 2 minutes, one CPU busy; 2048-run file | `fsync()` = -1 "Bad data"; `open(O_NOCACHE)` = -1 "Bad data" after 0.6 s |
| x86_64 VM (nightly hrev60072+3365), this PR's stack on main c95e0cc8e0; 8192-run file | (as above) | `fsync()` = -1 "Bad data"; `open(O_NOCACHE)` = -1 "Bad data" at once; one summary log line per failed run |
| x86 gcc2 VM (nightly hrev60072+2732), this PR's stack | | `fsync()` = -1 "Bad data"; `open(O_NOCACHE)` = -1 "Bad data" at once; the truncate load below for 2 minutes: 0 errors, `checkfs -c` clean |

- With the change, the file was then removed, the volume unmounted, and `checkfs -c` found no blocks lost or used twice.
- Regression soak on a working disk (laptop, USB disk): 4 files written at random offsets, each `fsync()`ed every 8 writes and `msync(MS_SYNC)`ed through a shared mapping every 32, while another thread cuts each file to a random size every 1-5 ms, with `stress-ng --hdd 2 --hdd-opts fsync,wr-rnd` alongside. With the change, 30 minutes: 37,265 `fsync()` and 9,314 `msync()` calls, 0 errors, stress-ng passed; without it, 10 minutes, 0 errors as well. `checkfs -c` clean after both.
- The same load (without stress-ng) for 10 minutes on the x86_64 VM's AHCI disk with the stack, 3 runs: about 82,000 `fsync()` and 20,500 `msync()` calls each, 0 errors, `checkfs -c` clean. One more run with the stack on main alone hit the `dma_resources.cpp:656` assertion that #1758 fixes (DMA code, not touched here); with #1758 added, 2 of 2 runs passed.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
