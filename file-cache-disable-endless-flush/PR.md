Title: kernel/vm: report that modified pages could not be written

`vm_page_write_modified_page_range()` always returned `B_OK`. Pages that could not be written stayed modified, but their error was dropped. Two things followed from that:

1. `fsync()` and `msync(MS_SYNC)` returned 0 although the data never reached the disk.
2. `VMCache::FlushAndRemoveAllPages()` writes the modified pages and repeats until none is left, and only stops early on an error. Since none came, it tried the same pages forever. `file_cache_disable()` uses it, so opening a file with `O_NOCACHE` never returned and kept one CPU busy. Mounting a disk image opens it that way. Found when a `mount` of an image used a CPU for 8 minutes until the machine was reset.

This returns the first error. `FlushAndRemoveAllPages()` already stops at one, so `open(O_NOCACHE)` now fails with it, and `fsync()`/`msync()` report it. POSIX lists [EIO] for `fsync()` when "an I/O error occurred while reading from or writing to the file system"; Linux (since 4.13, per file) and FreeBSD report write-back errors in `fsync()` too.

A short write is not an error of the disk: the file was cut after its pages were taken. `PageWriteTransfer::SetStatus()` turned that into `B_ERROR`, which could not be told apart from a failing disk. It now gives `B_PARTIAL_WRITE`, which is not reported. Otherwise such pages are handled as before (`Done()` fails for any status but `B_OK`).

Callers that ignore the result are unchanged: freeing unused vnodes, `sync`, `delete_area()`, and the file cache's write-behind.

Haiku has the same code. air/OS fixed it in its own synchronous write path, which returns the first failed transfer's error.

## Revert plan

Revert the commit. Nothing depends on it; `fsync()` then again succeeds for data that could not be written, and `open(O_NOCACHE)` loops again when the file's pages can't be written.

## How this was tested

A file whose write-back keeps failing: on a fresh BFS volume (2048-byte blocks), a file of 2048 or 8192 separate block runs. Its write-back fails with "Bad data" every time (the double indirect range, #1493, still open). The file is rewritten through the cache and `fsync()`ed, then opened with `O_NOCACHE`. Kernels built from main 76688df9fd with and without the commit (`vm_page_writer.cpp` is the same on the current main), BFS from main in both, md5 of the loaded files checked after each restart.

| | Without the change | With the change |
|---|---|---|
| x86_64 laptop (real hardware, USB disk, nightly hrev60072+3092) | `fsync()` = 0 (also on the nightly's own kernel); 2048-run file | `fsync()` = -1 "Bad data"; `open(O_NOCACHE)` = -1 "Bad data" after 0.6 s |
| x86_64 VM (nightly hrev60072+2732) | `fsync()` = 0; `open(O_NOCACHE)` still running after 7 minutes, one CPU busy; 8192-run file | `fsync()` = -1 "Bad data"; `open(O_NOCACHE)` = -1 "Bad data" after 6.4 s |
| x86 gcc2 VM (nightly hrev60072+2732, kernel built there) | `fsync()` = 0; `open(O_NOCACHE)` still running after 2 minutes, one CPU busy; 2048-run file | `fsync()` = -1 "Bad data"; `open(O_NOCACHE)` = -1 "Bad data" after 0.6 s |

- With the change, the file was then removed, the volume unmounted, and `checkfs -c` found no blocks lost or used twice.
- Regression soak on a working disk (laptop, USB disk): 4 files written at random offsets, each `fsync()`ed every 8 writes and `msync(MS_SYNC)`ed through a shared mapping every 32, while another thread cuts each file to a random size every 1-5 ms, with `stress-ng --hdd 2 --hdd-opts fsync,wr-rnd` alongside. With the change, 30 minutes: 37,265 `fsync()` and 9,314 `msync()` calls, 0 errors, stress-ng passed; without it, 10 minutes, 0 errors as well. `checkfs -c` clean after both.
- On the x86 gcc2 VM, a stress test that truncates files while they are fsync()ed (trfs) makes the VM stop answering with and without this change, on main 76688df9fd alike. It is not caused by this change. With #1593 and #PWFW (which logs one line per run instead of one per page; merge it first) trfs runs through on the x86 gcc2 VM.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
