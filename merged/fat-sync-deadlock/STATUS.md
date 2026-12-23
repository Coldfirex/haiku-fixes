# fat-sync-deadlock

FAT: dosfs_sync() can deadlock with the page writer.

## Found by
FAT soak of pw-stack6 on VM 108, x86_64, 2026-12-17 (stress-ng --revio 2 on a FAT scratch disk plus sync in a loop). Kernel stacks
in ../vfs-notifier-vnode-free/evidence/fat-deadlock-kdl-108-x86_64.txt:
- sync: dosfs_sync() holds mnt_mtx and pm_fatlock (writer) -> _dosfs_sync() -> sync_all_files() -> file_cache_sync() ->
  FileMap::Translate() waits for the file's "file map" mutex.
- page writer: VMVnodeCache::WriteAsync() -> FileMap::_Cache() holds the "file map" mutex -> dosfs_get_file_map() ->
  get_nth_fat_entry() waits for pm_fatlock (reader).
- every other caller of the volume (dosfs_read_fs_stat()) waits for mnt_mtx: the volume is stuck until restart.

## Duplicate check, 2026-12-17
The same lock order (mnt_mtx + pm_fatlock writer around _dosfs_sync(), which syncs file data) is in RenkuOS main 4015550761,
Haiku 7389c88b57, air/OS (airos-works/haiku eab01b2c90) and R5OS d206ac3407 (both kernel trees). No RenkuOS PR or issue on it
(searched "fat sync deadlock", "dosfs_sync", "fatlock").

## Plan
1. Show it on plain main (same soak phase, VM 108 or 109), without the page writer stack.
2. Fix: write the file data (sync_all_files()) before taking pm_fatlock in dosfs_sync(); check every other _dosfs_sync() caller
   (they pass data = false) and the lock order of get_vnode() under mnt_mtx.
3. Soak on both architectures, REVIEW.md, PR.

## First version (4f8243105d) hung on VM 109, x86_gcc2, 2026-12-17
Stock 2732 kernel, fat of the fix as non-packaged add-on (loaded path checked). Round 1 of fatdl-remote.sh: a sync did not return
after 8 syncs. Stacks (evidence/v1-vcache-hang-109-x86.txt): sync in sync_all_files() -> put_vnode() -> free_vnode() ->
dosfs_remove_vnode() -> vcache_vnid_to_loc() waits for the vcache lock (reader), which sync_all_files() already holds as reader;
stress-ng in dosfs_create() -> vcache_loc_to_vnid() waits for it too, so a writer is queued. Before, pm_fatlock (writer) kept creates
and removals out during sync_all_files(); the first version took that away. Fixed in e4542959e7: sync_all_files() notes the vnids
under the lock and gets, syncs and puts the nodes after dropping it. Test runs again.

## Second version (e4542959e7) on both VMs, 2026-12-17: passes; plain main hangs
fatdl.sh: own snapshot, fat built in the same tree from fat-sync-deadlock and from main f975fabb3d, installed as a non-packaged
add-on (stock 2732 kernel), loaded path checked after every mount (listimage), the change proven by the size of dosfs_sync.
Each round: FAT scratch disk, stress-ng --revio 2 for 10 min, copies of a 16 MiB file, sync every 2 s; a hang = a sync that does
not return within 120 s.
- VM 109 (x86_gcc2, spinning disk): fix (fat d6c6fd38) 3 of 3 rounds, 59/65/64 syncs, copies the same, unmount fine.
  Plain main (293a99fb): hung before the first sync returned; stack: sync in dosfs_sync() -> sync_all_files() ->
  VMCache::WriteModified() -> FileMap::Translate() waits for the file map mutex (the deadlock above).
- VM 108 (x86_64, SSD): fix (d9ca9897) 3 of 3 rounds, 67/76/67 syncs, copies the same. Plain main (5276b2ba): hung the same way.
- stress-ng "failed: 1" in some fix rounds (109: 2 and 3, 108: 3): "revio: ftruncate failed ... Interrupted system call" when its
  own timeout signal arrives. The same line is in the first FAT soak with unchanged fat code (234b4ccc), and POSIX lets
  ftruncate() fail with EINTR when a signal is caught: not from this change.
Evidence: evidence/fatdl-109.txt, fatdl-108.txt, base-hang-109-kdl.txt, base-hang-108-kdl.txt, fatdl.sh, fatdl-remote.sh.
Next: laptop (USB disk as FAT, real hardware, fix only), REVIEW.md, PR.md.

## REVIEW.md check, 2026-12-17
- Size: 2 files, +61/-23, one driver. Trailers present, no code from elsewhere, no new file, lines within 80 columns.
- Callers: _dosfs_sync() keeps its data argument; every other caller passes false, dosfs_sync() now also does (data first,
  outside the locks). Unmount does not sync file data here. Lock order now: vcache (read, only to note IDs) and nothing
  else while get_vnode()/file_cache_sync()/put_vnode() run; mnt_mtx -> pm_fatlock for the metadata as before.
- Error paths: get_vnode() failing with B_ENTRY_NOT_FOUND/B_BUSY = removed meanwhile, not counted as an error; malloc
  failure returns B_NO_MEMORY (Known limits). 32/64-bit: ino_t array, no size assumption.
- Sections 3/4: file system write path = high risk: both architectures with a reproducer before/after, real hardware
  (laptop USB disk, running), revert plan in PR.md. Section 9: lock order, references and error paths above; no on-disk change.
PR.md drafted; laptop row still TODO.

## 2026-12-18: submitted as RenkuOS/Source#1615
Rebased onto main (head 94730af46f, range-diff "=" with the tested e4542959e7; main has no FAT driver changes
since f975fabb3d). Duplicate check again: no RenkuOS PR; upstream Haiku's latest FAT commits are unrelated
(label handling, identify/mkdir, dummy volume). Real hardware: not run. The laptop try was invalid (the 2 TB USB
disk mounted read-only under FAT, and the FAT boot sector then stopped the laptop's BIOS at "disk not bootable";
sector 0 is zeroed now). The PR text says so; the change is lock order only.

## 2026-12-18 04:32-05:30: real hardware (laptop), for the review on #1615
The reviewer (12akakor) asked for a FAT32 USB run with a copy loop and sync every 2 s for 10 minutes, then df and
unmount. Laptop on stock 2732 (kernel d4292f36), fat d9ca9897 (built from e4542959e7, the PR's content) as a
non-packaged add-on, loaded at mount (checked each round). Volume: 8 GiB FAT32 (LBA) partition at 1 MiB on the
2 TB USB disk, made through the disk device API (evidence/rescan.cpp; the whole disk mounts read-only because the
driver refuses writes above 2 TB). 3 x 10 min fatdl32-remote.sh: 18, 17, 16 syncs, copies intact, unmounted each
time; stress-ng revio counted the known ftruncate EINTR at its timeout. Extra 2-minute round with df: mounted
read-write (flags ----P-W), 8.0 GiB, 17 syncs, copies intact, unmounted. Driver log: fatbits = 32, no errors, no
panic. main not run on the laptop (nobody could reset it). Evidence: evidence/fatdl-laptop-fat32.txt, lapfat2.sh.
Side finding: the disk device manager's Uninitialize of that partition map never returned (helper thread stuck in a
kernel wait; partition node stays until reboot). Not related to the FAT change; sector 0 was zeroed with dd instead.
Also: CreateChild fails with B_BAD_VALUE in the kernel if name/parameters are NULL (DriveSetup passes "").

## 2026-12-20 01:45: seen again on main, x86_64 (VM 108), without the page writer stack
In the block cache v2 A/B (block-cache-unused-write-assert, run fix2: main 5e6e94a9e7 + block cache v2 only, no
#1615), revio 2 on a FAT scratch disk stopped after about 10 min: the FAT page writer waited for pm_fatlock (reader)
in get_nth_fat_entry() <- dosfs_get_file_map() <- FileMap::_Cache() <- VMVnodeCache::WriteAsync(), and the sync
command waited for a mutex (mnt_mtx). Same shape as Found by; the holder's stack was not captured (script fixed).
This covers plan step 1 (on main without the page writer stack) except for the holder's stack. Evidence:
../../submitted/block-cache-unused-write-assert/evidence/ab-main-v2-revio-fat-boot-108-x86_64-2026-12-20.txt (######## fix2).

## Review 2026-12-21
dcbeckman approved (QEMU x86_64, 4 writers + sync loop: main hung, PR 2 x 55 s passed, fsck.fat clean); found a
second hang the change fixes (unlink node lock vs vcache lock). Added to the description; comment follow-up in TODO.

## 2026-12-21: merged

Merged as RenkuOS PR 1615, merge 70c71eb1, 2026-12-21 17:38 UTC (approved by dcbeckman). Follow-up still open: the sync_all_files() comment about the unlink/sync hang (hf TODO).
