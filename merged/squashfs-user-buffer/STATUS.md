# squashfs-user-buffer (two squashfs fixes)

Owner perf-scaling (4b00da), branch squashfs-user-buffer (afdabb8a8e, on main f8d514a376), PR #2404, MERGED 2026-12-31 (ea433a0515, by KevinAdams05).

## Bugs
1. While memory is low, the file cache is bypassed and squashfs_read_pages() gets the buffer of the program. squashfs used plain memcpy()/memset() on it: "SMAP violation" on x86_64 with SMAP, "_mutex_lock(): double lock" without.
2. On 32 bit, reads around k * 4 GiB before the end of a file larger than 4 GiB returned zeros without an error.

Same kind of bugs as in ntfs-user-buffer-io. Upstream Haiku and R5OS have no squashfs; air/OS has a copy with both bugs. No other PR or issue found.

## Tests (VM, module of main and of the branch on hrev60072+4281, evidence/)
- x86_64 with SMAP: main panics at the first low memory read, the fix passes everything.
- x86_gcc2h, 1536 MB, twice: main has the first 1 MiB of a 4 GiB + 100 bytes file wrong, then panics (double lock); the fix passes everything. In run 2 only the panic of main was recorded, not its log.
- Still missing: real hardware (needed before ready), x86_64 without SMAP, other compressors.

## Reviews
- Code reviewer (merged agent): no blockers. Its note that the second commit message understated the bug is fixed.
- /code-review high: no important findings; its log shows that it read the diff.
- After the reviews only the commit messages changed.

## 2026-12-29: laptop run passed, #2404 ready for review
XPS 15 9560, x86_64: the test passed with enough memory and in 12 rounds with 2 MB free (evidence/x86_64-laptop-with-fix.txt).
Build: fs-null-file-cache/evidence/laptop-2026-12-29-build.txt. Duplicate check clean, CI green, reviews done.
