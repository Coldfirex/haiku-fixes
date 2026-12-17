When one program shortens a file while another one reads it, `read()` can return old contents of physical memory: pages that other, exited programs had used. This needs no special rights, only a file that both can open, and it happens with plenty of free memory as well.

**1. Pages that are read into the file cache.** `read_into_cache()` takes new pages, which aren't cleared, and reads the file into them. `read_pages_and_clear_partial()` is supposed to clear what the file didn't fill. If the file has been shortened to before the offset of the read, the length that still belongs to the file became negative. Stored in an unsigned variable it was a huge number, so nothing was cleared, although nothing had been read either. Now the offset is compared with the file size first.

**2. Reads past the cache.** When memory is low, reads of 64 kB and more go straight into the caller's buffer (`read_from_file()`). If the file was shortened in between, less is transferred than asked for, but `read()` still returned the full count, and the rest of the buffer kept what was in it before. Now the rest is cleared, as for a read through the cache.

`write_to_cache()` had the same gap for the first page of a write that doesn't start at a page boundary: what wasn't read kept the old contents of the physical page, which then became file data. The last page was already handled. I found this one by reading the code; the tests don't reach it on purpose.

The third commit adds a test, `file_cache_truncated_read_test`.

Not changed: a `read()` that overlaps with the shortening can still return the old length, with zeros where the file has ended.

## Other systems

POSIX says that reading past the end of a file returns no bytes, and unwritten parts read as zeros; nothing allows other data. The code is the same in Haiku master and air/OS (checked 2026-12-17). For R5OS I couldn't read the file.

## Revert plan

Revert the commits. Nothing depends on them; the old contents are then visible again.

## How this was tested

Programs read random parts of a 4 MB file while another one shortens and extends it; every byte must be the file's byte or zero. "Memory low" means that other programs use up the memory, so that reads bypass the cache. Wrong reads of all reads:

| Kernel | x86_64, memory free | x86_64, memory low | x86 gcc2, memory free | x86 gcc2, memory low |
|---|---|---|---|---|
| without the change | 41 of 201,453 | 235 of 330,782 | 44 of 141,957 | 142 of 172,151 |
| commit 1 | 0 of 244,574 | 38 of 236,211 | 0 of 199,232 | 17 of 290,882 |
| commits 1 and 2 | 0 of 180,763 | 0 of 257,976 | 0 of 171,751 | 0 of 121,600 |

- The new test fails without the change (x86_64, installed build hrev60072+2732, 3 of 3 runs of 25 s) and passes with it, with memory free and low.
- `stress-ng` with the change, both VMs: hdd, mmap, seek, file-ioctl and iomix pass. fallocate, readahead, copy-file and sendfile end at once on this build and show nothing.
- `checkfs` on the boot disks after the runs: no lost or doubly used blocks.
- Real hardware: LAPTOP-RESULT

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
