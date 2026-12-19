<!-- POSTED 2026-12-19 as #1686, branch vfs-truncate-negative 22b4023c83. -->
vfs: reject a negative size in write_stat

`ftruncate()` and `truncate()` with a negative length should fail with
`EINVAL`. They reach the file system as `write_stat` with `B_STAT_SIZE`,
and nothing checked the sign on the way. BFS checks it itself; FAT does
not. On a FAT volume:

- for a file with data, the call fails with `ENOSPC` instead of `EINVAL`;
- for an empty file, the call succeeds and the size becomes `ULONG_MAX`
  (18446744073709551615 on x86_64, 4294967295 on x86) without any
  clusters. On x86_64 every later write to the file then writes nothing
  and fails with `EIO`, and the page writer logs "Failed to write page".

Now `common_write_stat()`, `common_path_write_stat()` and
`attr_write_stat()` return `B_BAD_VALUE` for a negative `st_size` when
`B_STAT_SIZE` is set, before the file system sees it. Every caller,
from userland and in the kernel, goes through one of the three.

## Found by / Standard / Other systems

- **Found by:** stress-ng 0.21.04 `--hdd` on a FAT32 volume failed with
  "hdd: write failed ... (I/O error)" on x86_64. The stressor calls
  `ftruncate(fd, -1)` on purpose right after `ftruncate(fd, 0)` and
  expects it to fail.
- **Standard:** POSIX `ftruncate()` and `truncate()`: "[EINVAL] The
  length argument was less than 0."
- **Other systems:** Linux (`do_sys_ftruncate()`, `do_sys_truncate()`)
  and FreeBSD (`kern_ftruncate()`, `kern_truncate()`) return `EINVAL`
  in the system call, before the file system. Haiku, AirOS and R5OS have
  the same code as RenkuOS here.

## ABI

No structure or symbol changes. The behaviour changes for every file
system: `write_stat` with `B_STAT_SIZE` and a negative `st_size` now
fails with `B_BAD_VALUE`. BFS already returned that; FAT returned
`ENOSPC` or succeeded.

## Revert plan

Revert the commit; nothing on disk changes. A negative length then
reaches the file systems again, and FAT can again give an empty file
the size `ULONG_MAX`.

## How this was tested

A small program (`negtrunc`): write 4 KiB, `ftruncate(-1)`,
`truncate(-1)`, write again, truncate to 0, `ftruncate(-1)`, write
again. It passes if every negative call fails with `EINVAL`, the size
stays as it was, and the writes succeed.

| | x86_64 VM | x86 gcc2 VM |
|---|---|---|
| FAT before | `ENOSPC`; empty file: success, size 18446744073709551615, write `EIO` | `ENOSPC`; empty file: success, size 4294967295 |
| FAT after | `EINVAL` for all, sizes unchanged, writes work | the same |
| BFS before and after | `EINVAL` for all | the same |

- Kernel from main 76688df9fd plus other FAT fixes not yet merged, with
  and without this commit; only the kernel differed between the two
  runs. md5 of the loaded files checked after each restart.
- stress-ng `--hdd` on FAT (three runs in a light soak of the FAT volume
  and `/boot`): x86_64 before: failed with `EIO`; after: passed. x86:
  passed before and after, since writes still work there.
- Soak with the change, 6 runs of 300 s each: x86_64 all passed, 358
  copies compared, 0 differing; x86 all passed, 384 compared, 0
  differing. `checkfs -c /boot` exit status 0 before and after on both.
- Real hardware: Dell XPS 15 9560 laptop, FAT32 image on a USB disk;
  before: the same failures as on the VMs (`EIO`, hdd failed); after:
  negtrunc and hdd passed. Kernel from main 76688df9fd with and without
  this commit, nothing else changed, in a test package on hrev60072+3092;
  md5 of the loaded files checked after each restart.
- Stress run on the laptop with the change: `stress-ng --class filesystem
  --seq 0 -t 15s` on a fresh BFS on the USB disk: 248 passed (8 instances
  each), 0 failed; `checkfs -c` 0 not allocated, 0 already set, 0 could
  be freed, exit status 0.
- Builds: no new warnings, both architectures (x86_64 with `-Werror`).

## Known limits

FAT's own size check in `dosfs_wstat()` still only checks the maximum;
with this change a negative size can no longer reach it.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
