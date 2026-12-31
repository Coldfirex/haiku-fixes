# fat-null-file-cache

Panic when a file's cache can't be created. Branch fat-null-file-cache, head d6e85f5cd2, on main c639abb951. PR #2563, MERGED 2026-12-31 (4c0121a717, by KevinAdams05):
5ea520f18a fat: fail when a file cache can't be created
3e7f371f11 fat: report why an existing file can't be opened
b9d8729db2 fat: don't allocate memory to move an entry of the inode map
d6e85f5cd2 fat: check for missing memory when a node is set up

## Seen
VM 108, 2026-12-26, vm 85% + revio/hdd/dentry on FAT: ASSERT FAILED support.cpp:1374 (v_type == VDIR), low resource manager,
free_vnode() -> _dosfs_fsync() -> sync_clusters().

## Forced failure test (x86_64, VBox, test-only patch: file_cache_create()/file_map_create() fail by thread name)
300 creates per function, long names, then 200 opens each after a new mount.
| | c912b1908f | main |
|---|---|---|
| create | 600 of 600 fail with ENOMEM, no entry left, same name can be created after | "works", then no cache |
| unmount | ok | General system error |
| open after a new mount | no panic, contents right, but the error was ENOENT -> second commit | PANIC, page fault at 0x0 |
| fsck.fat -n of the volume | clean | not checked |

## Open
- done 2026-12-26 02:26: rerun with both commits (fnc-vbox2.sh): 600 of 600 creates and 400 of 400 opens fail with ENOMEM, everything works
  after, contents right, unmount ok, fsck.fat -n clean
- 32-bit (VM 109, fnc-109.sh, queued): low memory soak on FAT + forced failures, fix and base
- reviews running (code-reviewer agent, /code-review); then low memory soak on x86_64, dupcheck, PR.md with revert plan
- siblings, read 2026-12-26, own small changes after this one (from reading only, not reproduced):
  iso9660 (get_vnode hook stores the result unchecked, read hook passes it to file_cache_read() -> panic on NULL), exfat (both
  Inode constructors, ReadAt() the same), nfs4 (Inode::CreateInode()), btrfs (constructors). bfs_create_symlink is bfs-reset's.

## Reviews (2026-12-26)
The tables above are from the first two commits only (then c912b1908f, e546550653).
- /code-review medium: one finding, right: the cleanup in dosfs_create() calls vcache_set_entry(), which frees the entry and allocates a
  new one; without memory the entry was lost. unlink, rename and rmdir use it too (rename ignores the result). Third commit: relink
  the entry, no allocation.
- code-reviewer agent: no blockers; one path after createde() (pcbmap() error) still left the entry: fixed in the first commit. Also
  deget() used its calloc() unchecked: fourth commit. Seen, not changed: getblkx() in vfs_bio.c uses malloc(sizeof(struct buf)) unchecked
  (that file is changed by #2056 and #2079, follow-up after those); deget() leaks the node when readep() fails.
- Ponytail audit (mine): Bugs: none left. Risk: inode map relinking is used by every rename and unlink, so the test now moves 200 files 40
  times, overwrites and removes them. Scale: moving is one list walk instead of four plus an allocation. Untested: publish_vnode() and
  assign_inode() failing. Slow: nothing. Lean: net fewer lines in vcache.cpp.
- Next: all four commits again with the longer test: x86_64 (fnc-vbox3.sh), 32-bit + soak (fnc-109.sh); x86_64 soak; real hardware (USB stick).

## All four commits, x86_64 (VBox, fnc-vbox4.sh, 2026-12-26 04:41-05:14)
Kernel 8fc83708 (main + injection), fat ea526f60, loaded. The "errors"/"bad" counts are wrong results, not failed calls.
- create phase: 600 creates without a cache or map all fail with ENOMEM, no entry left, 400 created again: 0 wrong.
- open phase after a new mount: 400 opens fail with ENOMEM, then open and have the right content: 0 wrong.
- moves: 200 files renamed between two directories 40 times (same inode number, old name gone, content read each time), 200 renames over
  existing files, 100 removed: 0 wrong. Unmount fine both times, fsck.fat -n exit 0 (105 files).
- An earlier try (fnc-vbox3, 03:03) gave no result: the build was cut off when the VM closed the ssh connection.
- FAT16-sized 128 MB volume, files in a subdirectory only. Still open: 32-bit + soak (fnc-109.sh), x86_64 soak, root directory and FAT32, USB.

## 32-bit (VM 109, fnc-109.sh, 05:56-06:49, 2026-12-26)
Kernel 4421b475 (#2056 r2 + 3 vnode commits + injection) for both; fat 7f245bfd (4 commits) against 0bb3ce81 (without).
| test | without | with |
|---|---|---|
| low memory soak, 25 rounds | ended, unmount 0 | ended, unmount 0 |
| 600 forced create failures | creates "succeed", entries stay, unmount FAILS | 600 of 600 ENOMEM, none left, unmount 0 |
| 400 forced open failures + moves | not reached cleanly | 0 wrong, moves bad 0, unmount 0 |
fsck.fat -n of the volume with the fix: exit 0. checkfs -c /boot after: exit 0. The soak alone does not show the bug on 32-bit.

## 32-bit without the fix (VM 109): PANIC on open
Creates "succeed" without a file cache, the unmount fails, and the first open after the next mount panics (page fault at 0x0,
ip 0x80056aec). With the fix: 0 wrong, fsck.fat clean.

## Root directory on FAT32, FAT16 and FAT12 (x86_64, VBox, fnc-vbox5.sh, 2026-12-26 08:49)
Fix (4 commits) + the forced failure patch, loaded files checked. Files are created, opened, moved, replaced and removed in the root
directory while every third file cache or file map fails on purpose, then again after a new mount:
| volume | entries (want) | moved (want) | wrong results | fsck.fat -n |
|---|---|---|---|---|
| FAT32, 600 MB | 400 (400) | 100 (100) | 0 | exit 0 |
| FAT16, 128 MB | 80 (80) | 20 (20) | 0 | exit 0 |
| FAT12, 8 MB | 80 (80) | 20 (20) | 0 | exit 0 |
All unmounts worked, no panic. Still open: x86_64 low memory soak (fso-108.sh, queued), USB stick on the laptop (when the user is back).

## 2026-12-26 15:00: x86_64 soak, first try: panic that #2056 fixes, not from this branch
The soak build (fso-fix) did not contain #2056. After a few minutes: vm_page_fault at 0x0 in file_cache_disable(), called by
vn_fsync_buf() <- extendfile() <- createde() <- dosfs_create(). A directory has no file cache, and vn_fsync_buf() on main does not check.
#2056 adds that check. checkfs -c /boot after the reset: exit 0, 0 not allocated, 0 already set.
Rerun queued with #2056 in the build (fsp-108.sh, base 4281). The two branches merge without conflict. Test this branch only on top of #2056.

## Completeness review 2026-12-26 (incl. REVIEW.md pass and ponytail audit): no blockers
Merges cleanly with main c206f3bf17, #1772, #2056 and #2079. No duplicate PR; not fixed in Haiku, air/OS or R5OS.
Never exercised: failing publish_vnode(), assign_inode(), pcbmap() and the deget() allocation. Still missing: x86_64 soak, USB stick on the laptop.
Siblings checked again (by reading, not reproduced):
- a NULL reaches a crash: iso9660 kernel_interface.cpp:413, exfat Inode.cpp:46 and 77 (#1309 adds a check in ReadAt(), coordinate),
  nfs4 Inode.cpp:144, udf Icb.cpp:173 (only with SMAP)
- ntfs kernel_interface.cpp:387: checked, but on create the node is freed after publish_vnode(): use after free
- not affected: btrfs (read errors only, wrongly listed before), ext2, squashfs, packagefs, ufs2, userlandfs, write_overlay

## x86_64 low memory soak on top of #2056 (VM 108, fsp-108.sh, 2026-12-26 19:51-20:15)
Kernel b39e12e9, fat ff0c8c8b (this branch + #2056), loaded files checked. Only this build ran, there is no run without the fix to compare with.
- 25 of 25 rounds, no panic, FAT unmount 0. The panic of the first try (needs #2056) did not come back.
- checkfs -c /boot after: exit 0, 0 not allocated, 0 already set, 104,935 could be freed (the same number as in every earlier run on this disk, with and
  without fixes).
- Memory did get critical. Logged: FAT block 5308 could not be read 8 times (out of memory), _dosfs_fsync() out of memory twice, one page writer pass
  failed to write 84 pages (out of memory), 3 writes interrupted at the end of a round.
- NOT checked: contents of the FAT files, and fsck.fat of the volume. So this run shows no panic, not that no data was lost when memory ran out.
- Still open: USB stick on the laptop, a content check under low memory (bcx-remote.sh pft does one on an image, queued on VBox).

## 2026-12-30: content check under low memory, on top of #2056, build 4859; draft PR #2563 opened
G6VM 1, x86_64, FAT16 image file of 600 MB, 6 workers (create, write, read back, remove), memhog holds nearly all memory and swap:
60 s normal and 2 x 600 s with 1 MB free at the lowest point: no hang, no panic, 0 bad, 1860 files correct before and after mounting
again, fsck.fat -n without complaints. evidence/fsb-g6vm1-x86_64-with-2056.txt. This is the content check that was missing.
Same on G6VM 11 (x86_gcc2h, FAT32), 1 to 2 MB free: 0 bad, 2234 files correct before and after mounting again, fsck.fat -n without
complaints. evidence/fsb-g6vm11-x86_gcc2h-with-2056.txt
Duplicates checked again: no RenkuOS PR or issue; Haiku, R5OS and air/OS still store both results unchecked.
Merges cleanly with main, #2056 and #2434. Still open: USB stick on real hardware (laptop, needs a stick that may be erased).

## 2026-12-30: laptop with a USB stick, final review, #2563 ready
5 minutes normal, 3 x 10 minutes with 2 to 5 MB free: 0 bad, no panic, no hang, 7077 files correct before and after mounting again.
evidence/fsb-laptop-usb-with-2056.txt. No file cache was seen to fail in this run; that case is covered by the forced failures.
fsck.fat -n: the first try reported two directories without "." and ".." and 735 unused clusters, because the copy ended at 4 GiB and
both directories lie after that. With the rest of the used clusters copied from the unchanged stick: exit 0, nothing found.
/code-review on all four commits: no findings. Dupcheck clean (#2450 changes the same file for another bug). CI green.
If #2434 merges first, the new free(bsdNode) places must also destroy its lock. Next: approvals (file system: 2).
