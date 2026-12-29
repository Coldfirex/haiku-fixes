# ntfs-user-buffer-io (two ntfs fixes, and one open bug with compressed files)

Owner perf-scaling (4b00da), branch ntfs-user-buffer-io (7c9f9124b6, on main f8d514a376), draft PR #2403, opened 2026-12-29 as an exception that the maintainer of this repository agreed to. Real hardware is still to be tested before it is marked ready. The bug with compressed folders below is not part of it.

## Bugs with a fix
1. Kernel panic while memory is low. The file cache is bypassed then, and the buffer of the program goes to fs_read_pages()/fs_write_pages() as it is; libntfs uses plain memcpy() on it with the volume locked. "SMAP violation" on a CPU with SMAP, "_mutex_lock(): double lock" without. First seen on a laptop.
2. On 32 bit, reads and writes in files a little larger than 4 GiB are cut short. write() and fsync() report success, and data is lost.

Both are also in Haiku. No PR for either was found in RenkuOS, Haiku, R5OS or air/OS.

## Tests of the two commits
- Low memory, x86_64 VM with SMAP and without, x86_gcc2h VM: main panics each time, with the fix 0 failed (lowio.c).
- 4 GiB, x86_gcc2h: main has 6 of 10 files wrong, with the fix 10 of 10 right (big4.c). x86_64 with the fix: 10 of 10. The logs were lost in a rollback, these are the numbers from them.
- Stress, x86_64 VM, together with #2272 and #2383: 41 passed, 0 failed, 6 of the 10 rounds with 0 to 5 MB free.
- Still missing: real hardware, and lowio.c on x86_64 with both commits (the first commit alone passed).

## Reviews
Code reviewer: no blockers on the first commit. /code-review high on both: one finding, by reading: with little memory, a write that grows a compressed file could lose its end, as libntfs lowers data_size after the first part. Not reproduced, because the bug below comes first. A possible change is in evidence/untested-compressed-write-size.patch.

## Open bug, not fixed: files in a compressed folder can't be written properly (found 2026-12-29)
On unmodified main (hrev60072+4281, x86_64 VM), in an NTFS folder with the compression flag:
- all 8 cases of comp.c fail: the writes that make a file larger than 64 KiB return 0, and the file reads back as zeros with a size of 65536.
Single writes to a new file (compressed-writes.c, run with the two fixes and the untested patch loaded, not on main):
- 65537 bytes or more: write() returns 0, size 65536, all zeros
- 3000 bytes: size 4096 after fsync(); 40000 bytes: size 40960
- 100, 4096 and 65536 bytes are right. In a normal folder all sizes are right.
Memory isn't low in these cases, and neither fix changes it.

Cause, by reading: ntfs_attr_truncate() on a compressed file only grows it to the end of the current 64 KiB compression block, whatever size was asked for ("do not request upsizing of compressed files unless being able to face the consequences"). fs_write() uses it to grow the file and then takes na->data_size as the new size, so the file cache cuts off or rejects the write. Files that already exist and are compressed are probably hit too when they grow; not tested. The test sets the flag on the root folder directly in the MFT, as we have no tool for it. Not checked against a volume made by Windows, and not checked in Haiku.

## 2026-12-29: laptop run passed, #2403 ready for review
XPS 15 9560, x86_64: 12 low memory rounds, 0 failed; 10 of 10 files around 4 GiB right (evidence/x86_64-laptop-with-fix.txt). Needs 2 approvals (write path).
Build: fs-null-file-cache/evidence/laptop-2026-12-29-build.txt. Duplicate check clean, CI green, reviews done.
