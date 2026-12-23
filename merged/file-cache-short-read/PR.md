<!-- POSTED 2026-12-19 as #1711, branch file-cache-short-read cad5076229. -->
Title: file_cache: don't return old memory when a file is shortened during a read

When one program shortens a file while another one reads it, `read()` can return old contents of physical memory: pages that other, exited programs had used. This needs no special rights, only a file that both can open, and it happens with plenty of free memory as well.

**1. Pages that are read into the file cache.** `read_into_cache()` takes new pages, which aren't cleared, and reads the file into them. `read_pages_and_clear_partial()` is supposed to clear what the file didn't fill. If the file has been shortened to before the offset of the read, the length that still belongs to the file became negative. Stored in an unsigned variable it was a huge number, so nothing was cleared, although nothing had been read either. Now the offset is compared with the file size first, and the size is read only once.

**2. Reads past the cache.** When memory is low, reads of 64 kB and more go straight into the caller's buffer (`read_from_file()`). If the file was shortened in between, less is transferred than asked for, but `read()` still returned the full count, and the rest of the buffer kept what was in it before. Now the rest is cleared, as for a read through the cache.

`write_to_cache()` had the same gap for the first page of a write that doesn't start at a page boundary: what wasn't read kept the old contents of the physical page, which then became file data. The last page was already handled. I found this one by reading the code; the tests don't reach it on purpose.

Not changed: a `read()` that overlaps with the shortening can still return the old length, with zeros where the file has ended.

## Which file systems

Any file system that reads through the file cache. On BFS, #1658 (open) makes a size change wait for reads that are in progress, so once it is merged this can't be reached through BFS any more. It still can through the other file systems that use the file cache (FAT, ext2, NTFS and others), and through BFS until then.

## Other systems

POSIX says that reading past the end of a file returns no bytes, and unwritten parts read as zeros; nothing allows other data. The code is the same in Haiku master, R5OS and air/OS (checked 2026-12-19).

## Revert plan

Revert the two commits. Nothing depends on them; the old contents are then visible again.

## How this was tested

Six programs read random parts of a 4 MB file while another one shortens and extends it; every byte must be the file's byte or zero. A seventh program first fills memory with 0x01 and exits, so its old pages are recognisable. "Memory low" means that other programs use up the memory, so that reads bypass the cache.

The file is on a freshly made BFS volume whose free space is zeros, with BFS from main *without* #1658, so that only the kernel differs between the two runs. (With #1658, BFS hides the bug, see above; and on a volume whose free space holds old data, a separate BFS bug, the one #1658 fixes, adds wrong reads of its own.) Kernel and BFS from main 76688df9fd, md5 of the loaded files checked after each restart, on the installed nightly hrev60072+2732.

| | Kernel | Memory free | Memory low |
|---|---|---|---|
| x86_64 | without the change | 46 wrong of 199,891 reads | 164 wrong of 342,507 |
| x86_64 | with the change | 0 of 176,942 | 0 of 231,830 |
| x86 gcc2 | without the change | 39 wrong of 171,212 | 353 wrong of 479,056 |
| x86 gcc2 | with the change | 0 of 174,188 | 0 of 275,074 |

The wrong bytes are 0x01, the pattern of the program that exited, and other old memory.

- A second test (one thread shortens the file with `ftruncate()` while others read it) failed on x86 gcc2 without the change and passed with it, with memory free and low. On the laptop with the change it failed once on the boot disk, whose free space holds old data, with random bytes. With all free memory first filled with 0x01, it passed 4 of 4 runs on a zeroed volume (memory down to 1.5 GB free in one), and 4 of 4 on the boot disk with BFS + #1658. So those bytes came from the disk, i.e. the BFS bug #1658 fixes.
- `stress-ng` with the change, both architectures: hdd, mmap, seek, file-ioctl and iomix pass with `--verify`. fallocate, readahead, copy-file and sendfile end at once on this build and show nothing.
- With BFS + #1658 (x86_64): 0 wrong reads with both kernels, i.e. no change in behaviour there.
- `checkfs` on the test volumes and boot disks after the runs: no blocks lost or used twice.
- Real hardware, x86_64 laptop (nightly hrev60072+3092; both kernels also carry #1592, the open block cache fix, because of an earlier hang under load on this machine that it may explain), zeroed BFS on a USB disk: without the change 5 wrong of 128,436 reads (memory free) and 15 of 279,534 ("memory low", which only got down to 25 GB free on this 32 GB machine); with it 0 of 126,222 and 0 of 250,909. The wrong bytes were 0x01 and other old memory; that volume was zeroed, so they can only have come from memory.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
