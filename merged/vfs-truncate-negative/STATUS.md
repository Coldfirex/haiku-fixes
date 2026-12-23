# vfs: ftruncate()/truncate() accept a negative length (FAT then sets the size to ULONG_MAX)

Status: OPENED 2026-12-19 as #1686 (branch vfs-truncate-negative 22b4023c83 on main 76688df9fd).

## Found by
stress-ng 0.21.04 --hdd on a FAT32 volume (x86_64): "hdd: write failed, errno=... (I/O error)", page writer
"PageWriteWrapper: Failed to write page ...: General system error". stress-hdd.c line 882 calls
`ftruncate(fd, (off_t)-1)` on purpose ("Exercise invalid ftruncate size, EINVAL"), right after
`ftruncate(fd, 0)`. Traced with two debug builds (fat-hdd-write-eio): the failing writes saw de_FileSize =
18446744073709551615.

## Reproducer (negtrunc.c here), VM 108 x86_64, STOCK 2732 (kernel d4292f36), 2026-12-19
FAT32 (fresh mkfs):
    ftruncate(-1): -1 errno No space left on device; size 4096        <- wrong errno, file intact
    truncate(-1): -1 errno No space left on device; size 4096
    empty file ftruncate(-1): 0 errno -; size -1                      <- succeeds, size ULONG_MAX
    write at 0: -1 I/O error; size -1                                 <- file unusable
BFS (/boot): EINVAL for all three, file unchanged (BFS checks it itself).

## Standard / other systems
POSIX ftruncate(): "[EINVAL] The length argument was less than 0." Linux do_sys_ftruncate() and
do_sys_truncate() return -EINVAL for length < 0 before calling the file system; FreeBSD kern_ftruncate() and
kern_truncate() too.

## Fix
Check in the VFS, so no file system has to: common_write_stat() (fd), common_path_write_stat() (path) and
attr_write_stat() (attribute fds) return B_BAD_VALUE (EINVAL) when B_STAT_SIZE is set with st_size < 0.
Duplicate check 2026-12-19: no RenkuOS PR ("ftruncate negative", "truncate negative size", "write_stat
st_size", "EINVAL ftruncate"); upstream Haiku, R5OS (haiku/), air/OS: no such check in vfs.cpp.

## Left before a PR
A/B both architectures (negtrunc + light FAT soak), REVIEW.md, completeness review (other size setters:
fs_write_stat from kernel callers, write_attr_stat; FAT's own bound check could also reject negatives),
PR.md with revert plan.

## A/B, VM 108 x86_64 (SSD), 2026-12-19 00:51 / 01:19 (main 1bc93cc89c + #1615 + #1657 + block cache v2 +
the 5 FAT fixes; only the kernel differs: base ae9f5701, fix 0805bd4d; bfs 83642875, fat 5759e000)
- negtrunc (binary built on the x86_64 build VM, md5 738bcb67):
  base: FAT FAIL (empty file ftruncate(-1) succeeds, size -1, then write EIO; ENOSPC for non-empty);
        BFS PASS.
  fix:  FAT PASS (EINVAL for all three, file intact, writes work); BFS PASS.
- light FAT soak (6 x 300 s):
  base: hdd FAILED on FAT in both phases (write EIO), all else passed; 436 copies, bad 0; panics 0.
  fix:  ALL phases passed on FAT and /boot, hdd included; 358 copies, bad 0; panics 0; checkfs -c /boot
        exit 0 before and after.
Evidence: evidence/ab-108-x86_64-{base,fix}-2026-12-19.txt. 32-bit next (VM 109).

## Completeness review (2026-12-19)
- Size setters: all go through write_stat. User: _user_write_stat (fd -> common_write_stat or
  attr_write_stat via fd ops; path -> common_path_write_stat), stat copied into the kernel and zero-filled
  first. Kernel: _kern_write_stat -> same functions (swap file sizing in VMAnonymousCache passes a positive
  size). userlandfs/FUSE file systems are behind the VFS. open(O_TRUNC) uses size 0. No other fd op writes
  stat (the three fd-op tables use common_write_stat; attributes use attr_write_stat).
- Order: the O_RDONLY check stays first (EINVAL either way); the check runs before any vnode lookup in the
  path variant, so a bad size is EINVAL even for a missing path. Linux returns EINVAL before the lookup too.
- No locks, no error paths changed; off_t is 64-bit on both architectures (st_size < 0 is the same test).
- Style: 80 columns, tabs, matches the surrounding checks. No new files (no SPDX needed).
- FAT's own bound (st_size >= MSDOSFS_FILESIZE_MAX) could also check < 0, but with the VFS check it is
  unreachable; left out to keep the change to one place.

## A/B, VM 109 x86 gcc2 (spinning disk), 2026-12-19 02:17 / 02:43 (same stack; base kernel 8aedff43,
fix f4921b4d; bfs 03eb478a, fat afc7844b)
- negtrunc (built on stock VM 109): base: FAT FAIL (ENOSPC for a file with data; empty file:
  ftruncate(-1) succeeds, size 4294967295, the next write still works), BFS PASS. fix: FAT PASS, BFS PASS.
- light soak: base and fix: all phases passed (hdd passes on x86 either way). fix: 384 copies, bad 0,
  panics 0. checkfs -c /boot exit 0 at all four points.
- Builds: fix build recompiled vfs.o, no warnings from it (old warnings in elf.cpp, interrupts.cpp etc.).
  x86_64: patched vfs.cpp compiled on the build VM with the exact jam flags (-Werror): 0 warnings;
  nm -S: attr_write_stat 0x2e->0x40, common_write_stat 0x3d->0x50, common_path_write_stat 0x82->0x9b.
Evidence: evidence/ab-109-x86-{base,fix}-2026-12-19.txt.
Left: REVIEW.md pass, final PR.md check, then open the PR.

## REVIEW.md §4: src/system/kernel/** is a high-risk path -> real hardware + stress run + revert plan
(PR.md's earlier "no real hardware" line was wrong; replaced.)

## Real hardware, laptop (Dell XPS 15 9560, x86_64), stock 3092, 2026-12-19 03:0x-03:45
Builds on the x86_64 build VM, shared tree at main 76688df9fd, full jam (-Werror): 0 warnings either way;
kernel main c75306ef / main + fix b9b9173e; bfs 83642875 and fat f32ad792 the same in both. symcheck: 0 missing.
Test packages from the 3092 hpkg (alan-be's t150 recipe), -9871 (main) / -9872 (fix); loaded md5 checked after each boot.
FAT = 2 GiB image file on a fresh BFS on the USB disk, registered with diskimage, mkfs FAT32 (tests/lv.sh).
- stock 3092: negtrunc FAT FAIL (empty file -> size -1, write EIO), USB BFS PASS, /boot PASS; stress-ng --hdd 2 on FAT
  60 s: failed 2 (write EIO). checkfs -c USB BFS rc 0.
- v0 kernel main: the same (FAT FAIL, hdd failed 2); checkfs rc 0.
- v1 kernel main + fix: negtrunc FAT/USB BFS//boot PASS; stress-ng --hdd on FAT passed 2, failed 0.
  The filesystem class on FAT was cut by the driver's 25 min timeout (no result). It was the wrong target anyway: fat
  main has the rename deadlock and the dirbuf double free (fixes pending), which the class hits on the VMs.
  -> rerun: v2 = fix kernel, filesystem class on a fresh BFS on the USB disk (tests/ls.sh, as t150's sn150.sh).
Stock 3092 restored and checked (kernel 088ec583, bfs 444af93b, fat b5ba3a19, haiku pkg f58b8282, haiku_devel 1).

## REVIEW.md (2026-12-19, REVIEW.md sha 9e9e8aa3)
- §1: Signed-off-by + Assisted-by in the commit and PR; no foreign code (Linux/FreeBSD/POSIX cited for behaviour only);
  How-tested names the hardware and the reproducer.
- §2: 1 file, +8 lines; one commit: small.
- §3/§4: src/system/kernel/** = high-risk: 2 approvals. Real hardware DONE (laptop, A/B), stress run: VMs both archs
  DONE, laptop BFS run in progress; revert plan in the PR. x86 gcc2 DONE (VM 109). Builds: 0 warnings (x86_64 -Werror,
  full jam), x86 no new warnings.
- §9: 1 error paths: early returns before any lock/reference/allocation; 2 no locks; 3/4 n/a; 5 st_size is user input:
  this is the check for it; 6 off_t is 64-bit on both archs, compared as signed; 7 n/a; 8 no struct/symbol change, but a
  behaviour change: write_stat with a negative B_STAT_SIZE now fails with B_BAD_VALUE for every file system (BFS already
  did; FAT returned ENOSPC or succeeded) -> stated in the PR; 9 same shape as the O_RDONLY check above it; 10 reproducer
  and after-fix results in the PR.
- Duplicates (2026-12-19): none in RenkuOS PRs/main, Haiku, R5OS, AirOS.

## Laptop stress run, v2 = kernel main + fix (b9b9173e), 2026-12-19 03:48-04:03
negtrunc FAT / USB BFS / /boot PASS again; stress-ng --hdd 2 on FAT passed 2, failed 0; checkfs rc 0.
stress-ng --class filesystem --seq 0 -t 15s on a fresh BFS on the USB disk: 248 passed (8 instances), 0 failed,
224 skipped (not on Haiku), metrics untrustworthy 0; rc 3 = stressors skipped. 03:52-04:01. checkfs -c: 0 not allocated,
0 already set, 0 could be freed, rc 0. Stock 3092 restored and checked, laptop released 04:03.
Evidence: evidence/laptop-v2-2026-12-19.txt, evidence/laptop-v2-soak-2026-12-19.txt.

## Opened 2026-12-19 as https://github.com/RenkuOS/Source/pull/1686
All gates met: both archs, soaks with full checkfs, real hardware (A/B + stress run), REVIEW.md, duplicate check
(rechecked before posting: none), revert plan, ABI note.
2026-12-23: MERGED as #1686 (merge commit 8f9103ee).
