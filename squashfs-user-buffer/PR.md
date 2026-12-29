## What this fixes

Two bugs in how squashfs reads file data.

**Kernel panic when memory is low.** When few pages are free, the file cache doesn't use its pages for a request. It passes the buffer of the program straight on to the file system. squashfs then wrote to that buffer with plain `memcpy()` and `memset()`, the former while the volume was locked:

- On a CPU with SMAP, the first such read panics: "SMAP violation".
- Without SMAP, touching the buffer can cause a page fault that needs the same volume, for example because the buffer is a mapped file on it. The thread then tries to lock the volume a second time: "PANIC: _mutex_lock(): double lock".

**Files over 4 GiB on 32 bit.** The number of bytes left in the file was converted to `size_t` before it was compared with the length of the request, which dropped its upper half. Around the affected offsets, programs got zeros instead of the data, without an error. In a file of 4 GiB + 100 bytes, this is already the case for the first read.

## The change

1. `squashfs_read_pages()` reads into a buffer in the kernel of up to 64 KiB if it was given the buffer of a program, and copies it with `user_memcpy()` while the volume isn't locked. A bad address is returned as `B_BAD_ADDRESS`. Kernel buffers, which is what the file cache normally passes, are used directly as before.
2. The two sizes are compared as `off_t`.

## Revert plan

Revert the two commits; they can also be reverted one at a time, in any order. squashfs is read-only, and no setting or API changes, so there is nothing to clean up. After a revert, the panic and the wrong data come back.

## How this was tested

On a virtual machine, comparing the modules of main and of this branch on build hrev60072+4281 (built 2026-12-25), with a volume made by mksquashfs (gzip, 128 KiB blocks).

| Test | main | with the change |
|---|---|---|
| 12 rounds of reading an 8 MiB file with 0 to 3 MB free, x86_64 with SMAP | panic at the first read: "SMAP violation" | passed |
| The same, x86_gcc2h (32 bit), two runs | panic: "_mutex_lock(): double lock" | passed |
| While memory is low: a file of zeros, a mapped file of the same volume as the buffer, a bad address (`EFAULT`) | not reached | passed on both |
| File of 4 GiB + 100 bytes, x86_gcc2h: first 1 MiB and the last 100,100 bytes | first 1 MiB wrong | passed |
| The same, x86_64 | not recorded | passed |

Not tested: x86_64 without SMAP, and volumes with other compressors.

On real hardware: Dell XPS 15 9560 (8 CPUs, 32 GB, BFS on NVMe, x86_64), with this change and other fixes of mine ([build](https://github.com/Coldfirex/haiku-fixes/blob/main/fs-null-file-cache/evidence/laptop-2026-12-29-build.txt)). The same test passed twice, once with enough memory and once with 12 rounds while only 2 MB were free ([output](https://github.com/Coldfirex/haiku-fixes/blob/main/squashfs-user-buffer/evidence/x86_64-laptop-with-fix.txt)). main was not run there.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
