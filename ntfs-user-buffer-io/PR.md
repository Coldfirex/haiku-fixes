## What this fixes

Two bugs in how ntfs reads and writes file data. Both are also in Haiku.

**Kernel panic when memory is low.** When few pages are free, the file cache doesn't use its pages for a request. It passes the buffer of the program straight on to the file system. ntfs handed that buffer to libntfs, which uses plain `memcpy()` on it while the volume is locked:

- On a CPU with SMAP, the first such read or write panics: "SMAP violation".
- Without SMAP it usually works, but if touching the buffer causes a page fault that needs the same volume, for example because the buffer is a mapped file on it, the thread tries to lock the volume a second time: "PANIC: _mutex_lock(): double lock".

**Files over 4 GiB on 32 bit.** The number of bytes left in the file was converted to `size_t` before it was compared with the length of the request, which dropped its upper half. In a file that is a little larger than 4 GiB, reads returned zeros instead of the data, and written data was silently lost, although `write()` and `fsync()` reported success.

## The change

1. `fs_read_pages()` and `fs_write_pages()` now share one function. The buffer of a program is copied in parts of up to 64 KiB through a buffer in the kernel, with `user_memcpy()` and while the volume isn't locked. A bad address is returned as `B_BAD_ADDRESS`. Kernel buffers, which is what the file cache normally passes, are used directly as before.
2. The two sizes are compared as `off_t`.

A large request from a program can now be interleaved with others every 64 KiB when memory is low. The file cache already unlocks between its own 128 KiB parts, so this was never guaranteed.

## Revert plan

Revert the two commits; they can also be reverted one at a time, the second one first. Nothing on disk, no setting, and no API changes, so there is nothing to clean up. After a revert, the panic and the lost data come back.

## How this was tested

On virtual machines, comparing the modules of main and of this branch on build hrev60072+4281 (built 2026-12-25).

| Test | main | with the change |
|---|---|---|
| Reads and writes with almost no free memory, x86_64 with SMAP | panic: "SMAP violation" | 12 rounds, 0 failed |
| The same, x86_64 without SMAP | panic: "_mutex_lock(): double lock" | 0 failed |
| The same, x86_gcc2h (32 bit) | panic: "_mutex_lock(): double lock" | 0 failed |
| Files a little larger than 4 GiB, x86_gcc2h | 6 of 10 files wrong | 10 of 10 right |
| The same, x86_64 | not run | 10 of 10 right |

- On x86_64 the low memory test ran with the first commit only; on x86_gcc2h with both.
- Stress test on x86_64 with SMAP, together with #2272 and #2383: 41 checks passed, 0 failed, in 10 rounds, 6 of them with 0 to 5 MB free.

**Known and not changed here:** files in a folder with the NTFS compression flag can't be written properly on main either: writes that make such a file larger than 64 KiB return 0. That is a separate bug. As it comes first, how this change behaves with growing compressed files could not be tested. By reading, once that bug is fixed, such a write could lose its end while memory is low, so the two need to be looked at together then.

On real hardware: Dell XPS 15 9560 (8 CPUs, 32 GB, BFS on NVMe, x86_64), with both commits and other fixes of mine ([build](https://github.com/Coldfirex/haiku-fixes/blob/main/fs-null-file-cache/evidence/laptop-2026-12-29-build.txt)). The low memory test passed, with 12 rounds while about 3 MB were free, and 10 of 10 files around 4 GiB were right ([output](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-user-buffer-io/evidence/x86_64-laptop-with-fix.txt)). This is the laptop on which the panic was first seen. main was not run there this time.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
